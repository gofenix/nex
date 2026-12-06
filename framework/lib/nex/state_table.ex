defmodule Nex.StateTable do
  @moduledoc false
  def ensure(table) do
    if :ets.whereis(table) == :undefined do
      :ets.new(table, [
        :named_table,
        :public,
        :set,
        read_concurrency: true,
        write_concurrency: true
      ])
    else
      table
    end
  rescue
    error in ArgumentError ->
      # Another caller may have created the named table since whereis/1.
      if :ets.whereis(table) == :undefined, do: reraise(error, __STACKTRACE__), else: table
  end

  def lookup(table, id, now \\ System.system_time(:millisecond)) do
    case :ets.lookup(table, id) do
      [{^id, _, expires_at} = row] when expires_at > now ->
        row
      [expired] ->
        :ets.delete_object(table, expired)
        nil
      [] ->
        nil
    end
  end
  def data(nil), do: %{}
  def data({_, data, _}), do: data
  def put(table, id, row, key, value, expiry) do
    if write(table, row, {id, Map.put(data(row), key, value), expiry.()}),
      do: value,
      else: put(table, id, lookup(table, id), key, value, expiry)
  end

  def delete(_table, nil, _key, _expiry), do: false
  def delete(table, {id, data, _} = row, key, expiry) do
    if Map.has_key?(data, key) do
      write(table, row, {id, Map.delete(data, key), expiry.()}) or
        delete(table, lookup(table, id), key, expiry)
    else
      false
    end
  end

  # Compare the whole row so concurrent writes to distinct keys do not overwrite each other.
  def write(table, nil, new_row), do: :ets.insert_new(table, new_row)
  def write(table, {id, data, expires_at}, new_row) when is_binary(id) do
    :ets.select_replace(table, [
      {{id, :"$1", expires_at}, [{:"=:=", :"$1", {:const, data}}], [{:const, new_row}]}
    ]) == 1
  end

  def write(table, {id, data, expires_at}, {id, new_data, new_expiry}) do
    :ets.select_replace(table, [
      {{:"$1", :"$2", expires_at},
       [{:"=:=", :"$1", {:const, id}}, {:"=:=", :"$2", {:const, data}}],
       [{{:"$1", {:const, new_data}, new_expiry}}]}
    ]) == 1
  end

  def cleanup_expired(table) do
    now = System.system_time(:millisecond)
    :ets.select_delete(table, [{{:_, :_, :"$1"}, [{:<, :"$1", now}], [true]}])
  end
end
