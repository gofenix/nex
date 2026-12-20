defmodule Nex.StateTable do
  @moduledoc false
  alias Nex.ReplicatedState

  def cleanup?, do: local?() or Nex.Config.state_node() == :mnesia
  def local?, do: Nex.Config.state_node() in [nil, node()]

  # Only supervised processes create shared tables. An RPC worker exits as soon
  # as the call returns and would take any table it created with it.
  def run(table, operation) do
    case Nex.Config.state_node() do
      :mnesia ->
        ReplicatedState.transaction(operation)

      nil ->
        ensure(table)
        operation.()

      owner when owner == node() ->
        run_shared(table, operation)

      owner ->
        :erpc.call(owner, __MODULE__, :run_shared, [table, operation], 5_000)
    end
  catch
    :error, {:erpc, reason} ->
      raise "Nex state node #{inspect(Nex.Config.state_node())} unavailable: #{inspect(reason)}"
  end

  def run_shared(table, operation) do
    unless Nex.Config.state_node() == node() and :ets.whereis(table) != :undefined do
      raise "Nex state table #{table} unavailable on #{node()}"
    end

    operation.()
  end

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
    if Nex.Config.state_node() == :mnesia do
      ReplicatedState.lookup(table, id, now)
    else
      lookup_ets(table, id, now)
    end
  end

  def delete(table, id) do
    if Nex.Config.state_node() == :mnesia,
      do: ReplicatedState.delete(table, id),
      else: :ets.delete(table, id)
  end

  defp lookup_ets(table, id, now) do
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

  def change(table, id, ttl, fun) do
    if Process.get(:nex_static_render),
      do: raise(ArgumentError, "Static pages cannot write request state")

    run(table, fn -> change_row(table, id, ttl, fun) end)
  end

  defp change_row(table, id, ttl, fun) do
    row = lookup(table, id)

    case fun.(data(row)) do
      {:keep, result} ->
        result

      {:write, updated, result} ->
        if write(table, row, {id, updated, System.system_time(:millisecond) + ttl}),
          do: result,
          else: change_row(table, id, ttl, fun)
    end
  end

  def write(table, row, new_row) do
    if Nex.Config.state_node() == :mnesia,
      do: ReplicatedState.write(table, new_row),
      else: write_ets(table, row, new_row)
  end

  # Compare the whole row so concurrent writes to distinct keys do not overwrite each other.
  defp write_ets(table, nil, new_row), do: :ets.insert_new(table, new_row)

  defp write_ets(table, row, new_row) do
    :ets.select_replace(table, replacement(row, new_row)) == 1
  end

  defp replacement({id, data, expires_at}, {id, new_data, new_expiry} = new_row) do
    if literal_key?(id) do
      [{{id, :"$1", expires_at}, [{:"=:=", :"$1", {:const, data}}], [{:const, new_row}]}]
    else
      [
        {{:"$1", :"$2", expires_at},
         [{:"=:=", :"$1", {:const, id}}, {:"=:=", :"$2", {:const, data}}],
         [{{:"$1", {:const, new_data}, new_expiry}}]}
      ]
    end
  end

  # A fully bound head lets ETS look up one key. Match variables and map
  # patterns can match other keys, so use the exact guard for uncertain terms.
  defp literal_key?(id) when is_binary(id) or is_number(id), do: true
  defp literal_key?(:_), do: false

  defp literal_key?(id) when is_atom(id) do
    case Atom.to_string(id) do
      <<"$", _::binary>> -> false
      _ -> true
    end
  end

  defp literal_key?(id) when is_tuple(id), do: Enum.all?(Tuple.to_list(id), &literal_key?/1)
  defp literal_key?(_), do: false

  def cleanup_expired(table, now \\ System.system_time(:millisecond)) do
    if Nex.Config.state_node() == :mnesia do
      ReplicatedState.cleanup_expired(table, now)
    else
      :ets.select_delete(table, [{{:_, :_, :"$1"}, [{:"=<", :"$1", now}], [true]}])
    end
  end
end
