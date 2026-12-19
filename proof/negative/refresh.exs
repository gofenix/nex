defmodule NegativeStateProofTest do
  use ExUnit.Case
  use Lynx.Case

  # Mutate only the lifted ETS branch. Reuse the positive race scenario unchanged.
  for {path, name} <- [
        {"../../framework/lib/nex/state_table.ex", :lookup_ets},
        {"../state.exs", :refresh}
      ] do
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand(path, __DIR__) |> File.read!() |> Code.string_to_quoted!()

    [definition] = Enum.filter(body, &match?({:defp, _, [{^name, _, _}, _]}, &1))

    {mutant, count} =
      Macro.prewalk(definition, 0, fn
        {{:., meta, [:ets, :delete_object]}, call, [table, {:expired, _, nil}]}, n ->
          {{{:., meta, [:ets, :delete]}, call, [table, Macro.var(:id, nil)]}, n + 1}

        {:expired, meta, nil}, n ->
          {{:_expired, meta, nil}, n}

        ast, n ->
          {ast, n}
      end)

    true = count == if(name == :lookup_ets, do: 1, else: 0)
    Code.eval_quoted(mutant, [], __ENV__)
  end

  laws "unsafe deletion" do
    law(concurrent_refresh, ensures: refresh(), proof: ~LEAN"lynx_counterexample (depth := 3)")
  end
end
