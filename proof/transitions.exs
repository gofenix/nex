defmodule NexTransitionsProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  define = fn name, args, expr ->
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: expr]]}, [], __ENV__)
  end

  vars = fn names -> Enum.map(names, &Macro.var(&1, nil)) end

  # Require the same bindings as the transaction before injecting the table snapshot.
  {_, [predicate]} =
    Macro.prewalk(source.(:replicated_state), [], fn
      {:__block__, _,
       [
         {:=, _, [{:active, _, _}, {:info, _, [:active_replicas]}]},
         {:=, _, [{:replicas, _, _}, {:info, _, [:disc_copies]}]},
         {:unless, _, [test, [do: {{:., _, [:mnesia, :abort]}, _, [:no_majority]}]]},
         {{:., _, [{:operation, _, _}]}, _, []}
       ]} = ast,
      acc ->
        {ast, [test | acc]}

      ast, acc ->
        {ast, acc}
    end)

  {gate, 4} =
    Macro.prewalk(predicate, 0, fn
      {:info, _, [item]}, n -> {Macro.var(item, nil), n + 1}
      {:node, _, []}, n -> {Macro.var(:local, nil), n + 1}
      ast, n -> {ast, n}
    end)

  define.(
    :gate,
    vars.([:majority, :local, :active, :replicas, :ram_copies, :disc_only_copies]),
    gate
  )

  {:and, _, [_, comparison]} = gate

  {counts, 4} =
    Macro.prewalk(comparison, 0, fn
      {:length, _, [var]}, n -> {var, n + 1}
      ast, n -> {ast, n}
    end)

  define.(:enough, vars.([:active, :replicas, :ram_copies, :disc_only_copies]), counts)

  laws "strict majority" do
    law(outnumber(a, d, r, o),
      requires: is_integer(a) and is_integer(d) and is_integer(r) and is_integer(o),
      ensures: enough(a, d, r, o) === a > d + r + o - a,
      proof: ~LEAN"""
      cases a <;> simp [«outnumber:requires/4»] at requires
      cases d <;> simp at requires
      cases r <;> simp at requires
      cases o <;> simp at requires
      simp [«outnumber:ensures/4», «enough/4»]
      split <;> split <;> first | rfl | omega
      """
    )
  end

  laws "replica gate" do
    cutoff(&Enumerable.member?/2)

    law(minority,
      ensures: gate(true, :a, [:a], [:a, :b, :c], [], []) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(quorum,
      ensures: gate(true, :a, [:b, :a], [:a, :b, :c], [], []),
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(nonmember,
      ensures: gate(true, :a, [:b, :c], [:a, :b, :c], [], []) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(disabled,
      ensures: gate(false, :a, [:a, :b, :c], [:a, :b, :c], [], []) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(small,
      ensures: gate(true, :a, [:a, :b], [:a, :b], [], []) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(ram_tie,
      ensures: gate(true, :a, [:a, :b], [:a, :b, :c], [:d], []) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(disc_only_tie,
      ensures: gate(true, :a, [:a, :b], [:a, :b, :c], [], [:d]) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )
  end

  state = source.(:state_table)
  [change] = Enum.filter(state, &match?({:defp, _, [{:change_row, _, _}, _]}, &1))

  {change, 1} =
    Macro.prewalk(change, 0, fn
      {{:., _, [{:__aliases__, _, [:System]}, :system_time]}, _, [:millisecond]}, n ->
        {100, n + 1}

      ast, n ->
        {ast, n}
    end)

  import Nex.StateTable, only: [data: 1]
  Code.eval_quoted(change, [], __ENV__)

  for {:def, _,
       [
         {name, _, args},
         [
           do:
             {{:., _, [{:__aliases__, _, [:StateTable]}, :change]}, _,
              [_, _, _, {:fn, _, [{:->, _, [params, expr]}]}]}
         ]
       ]} <- source.(:store),
      name in [:update, :delete] do
    define.(name, args ++ params, expr)
  end

  defp lookup(:rows, :id), do: Process.get(:row)

  # Supply the CAS outcome and log both arguments for independent assertions.
  defp write(:rows, expected, proposal) do
    Process.put(:attempts, [{expected, proposal} | Process.get(:attempts)])

    case Process.get(:conflict) do
      nil ->
        Process.put(:row, proposal)
        true

      winner ->
        Process.delete(:conflict)
        Process.put(:row, winner)
        false
    end
  end

  defp increment(data), do: update(:count, 0, fn n -> n + 1 end, data)

  defp retry do
    winner = {:id, %{count: 5, other: :saved}, 180}
    final = {:id, %{count: 6, other: :saved}, 110}
    Process.put(:attempts, [])
    Process.put(:conflict, winner)

    change_row(:rows, :id, 10, &increment/1) === 6 and
      Process.get(:attempts) === [{winner, final}, {nil, {:id, %{count: 1}, 110}}] and
      Process.get(:row) === final
  end

  defp concurrent_delete do
    old = {:id, %{count: 1, other: :old}, 120}
    winner = {:id, %{other: :new}, 180}
    Process.put(:attempts, [])
    Process.put(:row, old)
    Process.put(:conflict, winner)

    change_row(:rows, :id, 10, fn data -> delete(:count, data) end) === :ok and
      Process.get(:attempts) === [{old, {:id, %{other: :old}, 110}}] and
      Process.get(:row) === winner
  end

  defp run_worker(scenario) do
    parent = self()
    spawn(fn -> send(parent, scenario.()) end)

    receive do
      result -> result
    end
  end

  laws "store retry" do
    law(recompute, ensures: run_worker(&retry/0), proof: ~LEAN"lynx_check (depth := 8)")

    law(keep_winner,
      ensures: run_worker(&concurrent_delete/0),
      proof: ~LEAN"lynx_check (depth := 8)"
    )
  end
end
