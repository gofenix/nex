defmodule Nex.ReplicatedState do
  @moduledoc "Replicated page and session storage on an explicitly provisioned Mnesia cluster."
  require Logger

  @table :nex_replicated_state
  @attributes [:key, :data, :expires_at]

  @doc "Creates the state table once on at least three connected disk schema nodes."
  def provision!(nodes) do
    unless Node.alive?() and node() in nodes and length(Enum.uniq(nodes)) >= 3 and
             nodes -- :mnesia.system_info(:running_db_nodes) == [] do
      raise ArgumentError, "expected at least three running Mnesia nodes including this node"
    end

    case :mnesia.create_table(@table, attributes: @attributes, disc_copies: nodes, majority: true) do
      {:atomic, :ok} -> :ok
      {:aborted, reason} -> raise "Cannot provision Nex state: #{inspect(reason)}"
    end
  end

  @doc false
  def validate! do
    unless Node.alive?() and :mnesia.system_info(:is_running) == :yes and
             :mnesia.wait_for_tables([@table], 5_000) == :ok and
             info(:attributes) == @attributes and info(:type) == :set and
             info(:record_name) == @table and info(:majority) and
             info(:ram_copies) == [] and info(:disc_only_copies) == [] and
             node() in info(:disc_copies) and length(info(:disc_copies)) >= 3 do
      raise "Nex requires a provisioned majority Mnesia table #{@table} on this node"
    end

    transaction(fn -> :ok end)
  end

  defp info(item), do: :mnesia.table_info(@table, item)

  @doc false
  def transaction(operation) do
    # Mnesia's majority option protects updates. Reject minority reads as well.
    case :mnesia.transaction(
           fn ->
             active = info(:active_replicas)
             replicas = info(:disc_copies)

             unless info(:majority) and node() in active and length(replicas) >= 3 and
                      length(active) * 2 >
                        length(replicas) + length(info(:ram_copies)) +
                          length(info(:disc_only_copies)) do
               :mnesia.abort(:no_majority)
             end

             operation.()
           end,
           [],
           10
         ) do
      {:atomic, result} -> result
      {:aborted, reason} -> raise "Nex replicated state unavailable: #{inspect(reason)}"
    end
  end

  @doc false
  def lookup(table, id, now) do
    # A read may refresh session TTL, remove an expired row or precede an update.
    case :mnesia.read(@table, {table, id}, :write) do
      [{@table, _, data, expiry}] when expiry > now ->
        {id, data, expiry}

      [_] ->
        delete(table, id)
        nil

      [] ->
        nil
    end
  end

  @doc false
  def write(table, {id, data, expiry}) do
    :mnesia.write({@table, {table, id}, data, expiry})
    true
  end

  @doc false
  def delete(table, id), do: :mnesia.delete({@table, {table, id}})

  @doc false
  def cleanup_expired(table, now) do
    transaction(fn ->
      keys =
        :mnesia.select(
          @table,
          [{{@table, {table, :"$1"}, :_, :"$2"}, [{:"=<", :"$2", now}], [:"$1"]}],
          :write
        )

      Enum.each(keys, &delete(table, &1))
      length(keys)
    end)
  rescue
    error in RuntimeError ->
      Logger.warning("Nex state cleanup skipped: #{Exception.message(error)}")
      0
  end
end
