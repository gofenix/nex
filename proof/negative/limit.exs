defmodule NegativeLimitProofTest do
  use ExUnit.Case
  use Lynx.Case

  # Change one threshold in the extracted admission code and reuse the race.
  {:__block__, _, [{:defmodule, _, [_, [do: {:__block__, _, body}]]} | _]} =
    Path.expand("../../framework/lib/nex/rate_limit.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  [{:defp, _, [{:admit, _, args}, [do: expr]]}] =
    Enum.filter(body, &match?({:defp, _, [{:admit, _, _}, _]}, &1))

  table = Macro.var(:table, nil)

  {mutant, {1, 1}} =
    Macro.prewalk(expr, {0, 0}, fn
      {:@, _, [{:table, _, _}]}, {t, n} ->
        {table, {t + 1, n}}

      {:<=, meta, [count, {:max, _, _} = max]}, {t, n} ->
        {{:<=, meta, [count, {:+, [], [max, 1]}]}, {t, n + 1}}

      ast, acc ->
        {ast, acc}
    end)

  Code.eval_quoted({:defp, [], [{:admit, [], [table | args]}, [do: mutant]]}, [], __ENV__)

  {:defmodule, _, [_, [do: {:__block__, _, tests}]]} =
    Path.expand("../limits.exs", __DIR__) |> File.read!() |> Code.string_to_quoted!()

  [race] = Enum.filter(tests, &match?({:defp, _, [{:racing, _, _}, _]}, &1))
  Code.eval_quoted(race, [], __ENV__)

  laws "off-by-one quota" do
    law(over_admit, ensures: racing(), proof: ~LEAN"lynx_counterexample (depth := 5)")
  end
end
