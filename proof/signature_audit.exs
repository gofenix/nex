defmodule NexSignatureAuditTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/signature.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [head, _]} = defn <- body do
    {name, _, _} =
      case head do
        {:when, _, [call, _]} -> call
        call -> call
      end

    if name in [:combine, :negate, :coverage_result, :field, :bind] do
      Code.eval_quoted(put_elem(defn, 0, :def), [], __ENV__)
    end
  end

  defp classify(key, pattern, guard) do
    case bind(pattern, field({:req, "POST"}, key), {%{}, false}) do
      :error -> false
      {_, partial?} -> coverage_result(partial?, guard)
    end
  end

  laws "required fields" do
    cutoff(&Enumerable.reduce/3)

    law(body(meta, name),
      ensures: classify(:body, {:%{}, meta, [{"name", name}]}, true) === :unknown,
      proof: ~LEAN"exact ⟨8, fun _ _ => rfl⟩"
    )

    law(query(meta, key, value),
      ensures: classify(:query, {:%{}, meta, [{key, value}]}, true) === :unknown,
      proof: ~LEAN"exact ⟨8, fun _ _ => rfl⟩"
    )

    law(path(path),
      requires: is_binary(path),
      ensures: classify(:path, path, true) === :unknown,
      proof: ~LEAN"""
      cases path <;> simp [«path:requires/1»] at requires
      subst_vars
      exact ⟨8, fun _ _ => rfl⟩
      """
    )

    law(any_map(meta),
      ensures: classify(:headers, {:%{}, meta, []}, true) === true,
      proof: ~LEAN"exact ⟨8, fun _ _ => rfl⟩"
    )

    law(bad_field(meta),
      ensures: classify(:missing, {:_, meta, nil}, true) === false,
      proof: ~LEAN"exact ⟨8, fun _ _ => rfl⟩"
    )
  end

  laws "guard exceptions" do
    law(guard_failure(right),
      ensures:
        combine(:or, :invalid, right) === :invalid and
          combine(:and, :invalid, right) === :invalid and
          combine(:or, true, right) === true and
          combine(:and, false, right) === false,
      proof: ~LEAN"rfl"
    )

    law(independent(right),
      ensures: combine(:when, :invalid, true) === true and combine(:when, true, right) === true,
      proof: ~LEAN"rfl"
    )

    law(negation(partial),
      ensures: coverage_result(partial, negate(:invalid)) === false,
      proof: ~LEAN"rfl"
    )
  end
end
