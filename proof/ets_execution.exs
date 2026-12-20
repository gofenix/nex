defmodule NexEtsExecutionProofTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [{:__aliases__, _, [:Nex, :StateTable]}, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/state_table.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  # Compile the actual ETS paths. Leave all match specifications intact.
  defs =
    for {kind, _, [head, _]} = form <- body, kind in [:def, :defp] do
      call = if elem(head, 0) == :when, do: hd(elem(head, 2)), else: head
      {elem(call, 0), form}
    end

  [_, _] = Keyword.get_values(defs, :write_ets)

  for {name, form} <- defs,
      name in [:write_ets, :replacement, :literal_key?, :lookup_ets, :data] do
    Code.eval_quoted(form, [], __ENV__)
  end

  [
    {:def, _,
     [
       {:cleanup_expired, _, [table, {:\\, _, [now, _]}]},
       [do: {:if, _, [_, [do: _, else: {{:., _, [:ets, :select_delete]}, _, _} = cleanup]]}]
     ]}
  ] =
    Keyword.get_values(defs, :cleanup_expired)

  Code.eval_quoted({:defp, [], [{:cleanup_ets, [], [table, now]}, [do: cleanup]]}, [], __ENV__)

  # Specialize change_row to the local backend and freeze the two clock reads at 10.
  [change] = Keyword.get_values(defs, :change_row)

  {change, [:write, :time, :lookup]} =
    Macro.postwalk(change, [], fn
      {:lookup, meta, [table, id]}, seen ->
        {{:lookup_ets, meta, [table, id, 10]}, [:lookup | seen]}

      {{:., _, [{:__aliases__, _, [:System]}, :system_time]}, _, [:millisecond]}, seen ->
        {10, [:time | seen]}

      {:write, meta, args}, seen ->
        {{:write_ets, meta, args}, [:write | seen]}

      node, seen ->
        {node, seen}
    end)

  Code.eval_quoted(change, [], __ENV__)

  defp compare_rows(id, other) do
    table = :ets.new(:rows, [:set])
    initial = {id, %{x: 1}, 11}
    updated = {id, %{x: 2}, 12}
    stale = {id, %{x: 3}, 13}

    write_ets(table, nil, initial) and
      not write_ets(table, nil, stale) and
      not write_ets(table, {other, %{x: 1}, 11}, {other, %{x: 3}, 13}) and
      :ets.lookup(table, other) === [] and
      not write_ets(table, {id, %{x: 1.0}, 11}, stale) and
      not write_ets(table, {id, %{x: 9}, 11}, stale) and
      not write_ets(table, {id, %{x: 1}, 10}, stale) and
      write_ets(table, initial, updated) and
      not write_ets(table, initial, stale) and
      :ets.lookup(table, id) === [updated]
  end

  defp cleanup(id) do
    table = :ets.new(:rows, [:set])
    expired = {id, %{x: 1}, 10}
    fresh = {id, %{x: 1}, 11}

    :ets.insert(table, expired)

    cleanup_ets(table, 9) === 0 and
      write_ets(table, expired, fresh) and
      cleanup_ets(table, 10) === 0 and :ets.lookup(table, id) === [fresh] and
      cleanup_ets(table, 11) === 1 and :ets.lookup(table, id) === [] and
      cleanup_ets(table, 12) === 0 and not write_ets(table, fresh, expired)
  end

  defp compete(id) do
    table = :ets.new(:rows, [:set, :public])
    initial = {id, %{}, 11}
    a = {id, %{x: 1}, 11}
    b = {id, %{y: 2}, 11}
    :ets.insert(table, initial)
    parent = self()
    spawn(fn -> send(parent, write_ets(table, initial, a)) end)
    second = write_ets(table, initial, b)

    receive do
      first ->
        case {first, second} do
          {true, false} -> :ets.lookup(table, id) === [a]
          {false, true} -> :ets.lookup(table, id) === [b]
          _ -> false
        end
    end
  end

  defp cleanup_race(id) do
    table = :ets.new(:rows, [:set, :public])
    initial = {id, %{}, 10}
    fresh = {id, %{}, 11}
    :ets.insert(table, initial)
    parent = self()
    spawn(fn -> send(parent, write_ets(table, initial, fresh)) end)
    removed = cleanup_ets(table, 10)

    receive do
      changed ->
        case {changed, removed} do
          {true, 0} -> :ets.lookup(table, id) === [fresh]
          {false, 1} -> :ets.lookup(table, id) === []
          _ -> false
        end
    end
  end

  defp update(table, id, key) do
    change_row(table, id, 5, fn data -> {:write, Map.put(data, key, true), key} end)
  end

  defp retry(id) do
    table = :ets.new(:rows, [:set, :public])
    :ets.insert(table, {id, %{base: true}, 15})
    parent = self()
    spawn(fn -> send(parent, update(table, id, :a)) end)
    result = update(table, id, :b)

    receive do
      other ->
        other === :a and result === :b and
          :ets.lookup(table, id) === [{id, %{base: true, a: true, b: true}, 15}]
    end
  end

  laws "match specs" do
    cutoff(&Enumerable.reduce/3)
    law(binary_cas, ensures: compare_rows("sid", "other"), proof: ~LEAN"lynx_check (depth := 8)")

    law(tuple_cas,
      ensures: compare_rows({:session, :sid}, {:session, :other}),
      proof: ~LEAN"lynx_check (depth := 8)"
    )

    law(binary_expiry, ensures: cleanup("sid"), proof: ~LEAN"lynx_check (depth := 8)")
    law(tuple_expiry, ensures: cleanup({:session, :sid}), proof: ~LEAN"lynx_check (depth := 8)")
  end

  laws "racing writers" do
    cutoff(&Enumerable.reduce/3)
    law(binary_winner, ensures: compete("sid"), proof: ~LEAN"lynx_check (depth := 8)")
    law(tuple_winner, ensures: compete({:session, :sid}), proof: ~LEAN"lynx_check (depth := 8)")
    law(binary_cleanup, ensures: cleanup_race("sid"), proof: ~LEAN"lynx_check (depth := 8)")

    law(tuple_cleanup,
      ensures: cleanup_race({:session, :sid}),
      proof: ~LEAN"lynx_check (depth := 8)"
    )
  end

  laws "retry" do
    cutoff(&Enumerable.reduce/3)
    law(binary_retry, ensures: retry("sid"), proof: ~LEAN"lynx_check (depth := 12)")
    law(tuple_retry, ensures: retry({:session, :sid}), proof: ~LEAN"lynx_check (depth := 12)")
  end
end
