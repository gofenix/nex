defmodule NexRequestAuditTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [module, [do: {:__block__, _, forms}]]} =
    Path.expand("../framework/lib/nex/handler.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  # Keep the production caller identity when compiling the private clauses here.
  for {:defp, _, [{:unmatched?, _, _}, _]} = form <- forms do
    clause =
      Macro.prewalk(form, fn
        {:__MODULE__, _, _} -> module
        ast -> ast
      end)

    Code.eval_quoted(clause, [], __ENV__)
  end

  laws "request clause attribution" do
    law(direct(info, caller, tail),
      ensures:
        unmatched?(Demo, :save, %Nex.Req{body: %{}}, [
          {Demo, :save, [%Nex.Req{body: %{}}], info},
          {Nex.Handler, :invoke, 3, caller} | tail
        ]),
      proof: ~LEAN"rfl"
    )

    law(helper(info, caller, tail),
      ensures:
        not unmatched?(Demo, :save, %Nex.Req{}, [
          {Demo, :helper, [%Nex.Req{}], info},
          {Nex.Handler, :invoke, 3, caller} | tail
        ]),
      proof: ~LEAN"rfl"
    )

    law(recursive(info, caller, tail),
      ensures:
        not unmatched?(Demo, :save, %Nex.Req{body: %{"name" => "first"}}, [
          {Demo, :save, [%Nex.Req{body: %{}}], info},
          {Nex.Handler, :invoke, 3, caller} | tail
        ]),
      proof: ~LEAN"rfl"
    )

    law(nested(info, caller, tail),
      ensures:
        not unmatched?(Demo, :save, %Nex.Req{}, [
          {Demo, :save, [%Nex.Req{}], info},
          {Demo, :save, 1, caller} | tail
        ]),
      proof: ~LEAN"rfl"
    )
  end
end
