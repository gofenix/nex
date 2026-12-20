defmodule NexInputsProofTest do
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
    params = Enum.map(args, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], params}, [do: expr]]}, [], __ENV__)
  end

  for form <- source.("validator") do
    case form do
      {:defp, meta, [{:format_error, _, _}, _] = args} ->
        Code.eval_quoted({:def, meta, args}, [], __ENV__)

      {:defp, _, [{name, _, _}, _]} when name in [:reject, :custom_result] ->
        Code.eval_quoted(form, [], __ENV__)

      {:defp, _, [{:error, _, [rule, _]}, _]}
      when rule in [:required, :string, :number, :boolean] ->
        Code.eval_quoted(form, [], __ENV__)

      {:defp, _, [{:bounds, _, [rule, _, {bound, _, _}, _]}, [do: expr]]} ->
        # Keep the comparison and reject call, abstract only message interpolation.
        {expr, 1} =
          Macro.prewalk(expr, 0, fn
            {:<<>>, _, _}, n -> {Macro.var(:message, nil), n + 1}
            node, n -> {node, n}
          end)

        define.(rule, [:value, bound, :message], expr)

      _ ->
        :ok
    end
  end

  [{:defp, _, [_, [do: expr]]}] =
    for {:defp, _, [{:validate_size, _, [_, {:max, _, _}]}, _]} = form <- source.("upload"),
        do: form

  {expr, {1, 1}} =
    Macro.prewalk(expr, {0, 0}, fn
      {{:., _, [{:__aliases__, _, [:File]}, :stat]}, _, [_]}, {a, b} ->
        {Macro.var(:stat, nil), {a + 1, b}}

      {:error, {:<<>>, _, _}}, {a, b} ->
        {{:error, Macro.var(:message, nil)}, {a, b + 1}}

      ast, counts ->
        {ast, counts}
    end)

  define.(:size_result, [:stat, :max, :message], expr)

  for {:defp, _, [{:allowed, _, _}, _]} = form <- source.("upload"),
      do: Code.eval_quoted(form, [], __ENV__)

  [decision] =
    for {:defp, _, [{:allowed, _, [_, {:list, _, _}, _]}, [do: decision]]} <- source.("upload"),
        do: decision

  {decision, 1} =
    Macro.prewalk(decision, 0, fn
      {:<<>>, _, _}, n -> {Macro.var(:message, nil), n + 1}
      node, n -> {node, n}
    end)

  define.(:membership, [:value, :list, :message], decision)

  [phrase] =
    for {:def, _, [{:when, _, [{:pluralize, _, _}, _]}, [do: phrase]]} <- source.("helpers"),
        do: phrase

  {_, [choice]} =
    Macro.prewalk(phrase, [], fn
      {:if, _, _} = node, acc -> {node, [node | acc]}
      node, acc -> {node, acc}
    end)

  define.(:word, [:count, :singular, :plural], choice)

  laws "decisions" do
    cutoff(&Regex.run/2)
    cutoff(&String.Chars.to_string/1)

    law(map_input(key, value),
      ensures:
        error(:required, %{key => value}) === nil and
          error(:number, %{key => value}) === {:error, "must be a number"} and
          error(:boolean, %{key => value}) === {:error, "must be a boolean"} and
          error(:string, %{key => value}) === {:error, "must be a string"},
      proof: ~LEAN"rfl"
    )

    law(integer_input(n),
      requires: is_integer(n),
      ensures: error(:number, n) === nil and error(:required, n) === nil,
      proof: ~LEAN"""
      cases n <;> simp [«integer_input:requires/1»] at requires
      rfl
      """
    )

    law(optional(pattern, message),
      ensures: format_error(nil, pattern, message) === nil,
      proof: ~LEAN"rfl"
    )

    law(invalid(key, value),
      ensures: custom_result(%{key => value}) === {:error, "is invalid"},
      proof: ~LEAN"rfl"
    )

    law(invalid_list(head, tail),
      ensures: custom_result([head | tail]) === {:error, "is invalid"},
      proof: ~LEAN"rfl"
    )

    law(one(singular, plural),
      ensures: word(1, singular, plural) === singular,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(many(count, singular, plural),
      requires: is_integer(count) and count != 1,
      ensures: word(count, singular, plural) === plural,
      proof: ~LEAN"""
      cases count <;> simp [«many:requires/3»] at requires
      simp [«many:ensures/3», «word/3», requires] <;> apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(stat_failed(reason, limit, message),
      ensures:
        size_result({:error, reason}, limit, message) === {:error, "Cannot determine file size"},
      proof: ~LEAN"""
      simp [«stat_failed:ensures/3», «size_result/3»] <;> rfl
      """
    )

    law(min_ok(value, bound, message),
      requires: is_integer(value) and is_integer(bound) and value >= bound,
      ensures: min(value, bound, message) === nil,
      proof: ~LEAN"""
      cases value <;> simp [«min_ok:requires/3»] at requires
      cases bound <;> simp at requires
      simp [«min_ok:ensures/3», «min/3», «reject/2», requires] <;> rfl
      """
    )

    law(min_error(value, bound, message),
      requires: is_integer(value) and is_integer(bound) and value < bound,
      ensures: min(value, bound, message) === {:error, message},
      proof: ~LEAN"""
      cases value <;> simp [«min_error:requires/3»] at requires
      cases bound <;> simp at requires
      simp [«min_error:ensures/3», «min/3», «reject/2», Int.not_le.mpr requires] <;> apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(max_ok(value, bound, message),
      requires: is_integer(value) and is_integer(bound) and value <= bound,
      ensures: max(value, bound, message) === nil,
      proof: ~LEAN"""
      cases value <;> simp [«max_ok:requires/3»] at requires
      cases bound <;> simp at requires
      simp [«max_ok:ensures/3», «max/3», «reject/2», requires] <;> rfl
      """
    )

    law(max_error(value, bound, message),
      requires: is_integer(value) and is_integer(bound) and value > bound,
      ensures: max(value, bound, message) === {:error, message},
      proof: ~LEAN"""
      cases value <;> simp [«max_error:requires/3»] at requires
      cases bound <;> simp at requires
      simp [«max_error:ensures/3», «max/3», «reject/2», Int.not_le.mpr requires] <;> apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(size_result_ok(value, bound, message),
      requires: is_integer(value) and is_integer(bound) and value <= bound,
      ensures: size_result({:ok, %{size: value}}, bound, message) === :ok,
      proof: ~LEAN"""
      cases value <;> simp [«size_result_ok:requires/3»] at requires
      cases bound <;> simp at requires
      simp [«size_result_ok:ensures/3», «size_result/3», Lynx.Term.getMapKeys, requires] <;> rfl
      """
    )

    law(size_result_error(value, bound, message),
      requires: is_integer(value) and is_integer(bound) and value > bound,
      ensures: size_result({:ok, %{size: value}}, bound, message) === {:error, message},
      proof: ~LEAN"""
      cases value <;> simp [«size_result_error:requires/3»] at requires
      cases bound <;> simp at requires
      simp [«size_result_error:ensures/3», «size_result/3», Lynx.Term.getMapKeys, requires] <;> apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  laws "formatting" do
    cutoff(&Nex.Helpers.format_float/1)
    cutoff(&String.Chars.to_string/1)
    termination_suffix(&Nex.Helpers.format_number/1, ~LEAN"partial_fixpoint")

    law(binary_number(text),
      requires: is_binary(text),
      ensures: Nex.Helpers.format_number(text) === text,
      proof: ~LEAN"""
      cases text <;> simp [«binary_number:requires/1»] at requires
      simp [«binary_number:ensures/1», Elixir.Nex.Helpers.«format_number/1», requires, Lynx.Term.Bitstring.binarySegment_aligned] <;> apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  laws "lists" do
    cutoff(&Enumerable.member?/2)
    cutoff(&Enum.join/2)
    cutoff(&String.Chars.to_string/1)

    law(disabled(value, label),
      ensures: allowed(value, nil, label) === :ok,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(empty(value, message),
      ensures: membership(value, [], message) === {:error, message},
      proof: ~LEAN"exact ⟨0, fun _ _ => Erlang.erlang.«=:=/2_self» _⟩"
    )

    law(mismatch(value, item, message),
      requires: is_integer(value) and is_integer(item) and value != item,
      ensures: membership(value, [item], message) === {:error, message},
      proof: ~LEAN"""
      cases value <;> simp [«mismatch:requires/3»] at requires
      cases item <;> simp at requires
      refine ⟨0, fun _ _ => ?_⟩
      simp [«mismatch:ensures/3», «membership/3», Elixir.Enum.«__in__/2», Erlang.lists.«member/2», requires] <;> apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(member(value, label),
      ensures: allowed(value, [value], label) === :ok,
      proof: ~LEAN"""
      refine ⟨0, fun _ _ => ?_⟩
      simp [«member:ensures/2», «allowed/3», Elixir.Enum.«__in__/2», Erlang.lists.«member/2»] <;> rfl
      """
    )
  end
end
