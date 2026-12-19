defmodule NexLimitProofTest do
  use ExUnit.Case
  use Lynx.Case

  # Pass the anonymous table as an argument in place of the named ETS table.
  {:defmodule, _, [{:__aliases__, _, [:Nex, :RateLimit]}, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/rate_limit.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()
    |> elem(2)
    |> hd()

  [{:defp, _, [{:admit, _, args}, [do: expr]]}] =
    Enum.filter(body, &match?({:defp, _, [{:admit, _, _}, _]}, &1))

  table = Macro.var(:table, nil)

  {expr, 1} =
    Macro.prewalk(expr, 0, fn
      {:@, _, [{:table, _, _}]}, n -> {table, n + 1}
      ast, n -> {ast, n}
    end)

  Code.eval_quoted({:defp, [], [{:admit, [], [table | args]}, [do: expr]]}, [], __ENV__)

  {:__block__, _, [{:=, _, [{:count, _, _}, _]}, decision]} = expr
  params = Enum.map([:count, :max], &Macro.var(&1, nil))
  Code.eval_quoted({:defp, [], [{:decision, [], params}, [do: decision]]}, [], __ENV__)

  laws "integer admission thresholds" do
    law(allowed(count, max),
      requires: is_integer(count) and is_integer(max) and count <= max,
      ensures: decision(count, max) === :ok,
      proof: ~LEAN"""
      cases count <;> simp [«allowed:requires/2»] at requires
      cases max <;> simp at requires
      simp [«allowed:ensures/2», «decision/2», requires] <;> rfl
      """
    )

    law(denied(count, max),
      requires: is_integer(count) and is_integer(max) and count > max,
      ensures: decision(count, max) === {:error, :rate_limited},
      proof: ~LEAN"""
      cases count <;> simp [«denied:requires/2»] at requires
      cases max <;> simp at requires
      simp [«denied:ensures/2», «decision/2», Int.not_le.mpr requires] <;> rfl
      """
    )
  end

  defp racing do
    table = :ets.new(:limits, [:set, :public])
    id = {:default, :client, 60, 0}
    parent = self()
    spawn(fn -> send(parent, admit(table, id, 1)) end)
    current = admit(table, id, 1)

    receive do
      other ->
        denied = {:error, :rate_limited}

        ((current === :ok and other === denied) or (current === denied and other === :ok)) and
          :ets.lookup(table, id) === [{id, 2, 60}]
    end
  end

  defp separate do
    table = :ets.new(:limits, [:set])
    id = {:default, :client, 60, 0}
    longer = {:default, :client, 90, 0}
    next = {:default, :client, 60, 1}

    admit(table, id, 1) === :ok and
      admit(table, id, 1) === {:error, :rate_limited} and
      admit(table, next, 1) === :ok and
      admit(table, {:default, :other, 60, 0}, 1) === :ok and
      admit(table, {:other, :client, 60, 0}, 1) === :ok and
      admit(table, longer, 1) === :ok and
      :ets.lookup(table, longer) === [{longer, 1, 90}] and
      :ets.lookup(table, next) === [{next, 1, 120}] and
      :ets.lookup(table, id) === [{id, 2, 60}]
  end

  laws "fixed window admission" do
    law(one_winner, ensures: racing(), proof: ~LEAN"lynx_check (depth := 5)")
    law(separate_counters, ensures: separate(), proof: ~LEAN"lynx_check (depth := 5)")
  end
end
