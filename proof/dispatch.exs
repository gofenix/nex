defmodule NexDispatchProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  # Compile the generator as well as its fallback clause.
  [generator, fallback] =
    Enum.filter(source.("handler"), fn
      {:for, _, [_, [do: {:defp, _, [{:method_atom, _, _}, _]}]]} -> true
      {:defp, _, [{:method_atom, _, _}, _]} -> true
      _ -> false
    end)

  Code.eval_quoted(generator, [], __ENV__)
  Code.eval_quoted(fallback, [], __ENV__)

  endpoint = fn file, target ->
    [{:defp, _, [_, [do: body]]}] =
      Enum.filter(source.(file), &match?({:defp, _, [{^target, _, _}, _]}, &1))

    body
  end

  api = endpoint.("handler/api", :handle_endpoint)
  page = endpoint.("handler/page", :handle_page_action)

  # Match exactly one assignment for each extracted decision.
  for {body, target, operation, function, params} <- [
        {api, :method, :if, :effective_method, [:method, :methods]},
        {api, :allowed, :filter, :allowed, [:methods]},
        {api, :req, :if, :api_req, [:req]},
        {page, :req, :if, :page_req, [:req]}
      ] do
    {_, [expr]} =
      Macro.prewalk(body, [], fn
        {:=, _, [{^target, _, _}, {^operation, _, _} = rhs]} = ast, acc ->
          {ast, [rhs | acc]}

        {:=, _, [{^target, _, _}, {{:., _, [_, ^operation]}, _, _} = rhs]} = ast, acc ->
          {ast, [rhs | acc]}

        ast, acc ->
          {ast, acc}
      end)

    args = Enum.map(params, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{function, [], args}, [do: expr]]}, [], __ENV__)
  end

  [{:defp, _, [{:expired?, _, args}, [do: expr]]}] =
    Enum.filter(
      source.("static"),
      &match?({:defp, _, [{:expired?, _, [_, {:revalidate, _}]}, _]}, &1)
    )

  clock = Macro.var(:now, nil)

  {at, 1} =
    Macro.prewalk(expr, 0, fn
      {{:., _, [{:__aliases__, _, [:System]}, :system_time]}, _, [:millisecond]}, n ->
        {clock, n + 1}

      ast, n ->
        {ast, n}
    end)

  Code.eval_quoted({:defp, [], [{:expired_at?, [], args ++ [clock]}, [do: at]]}, [], __ENV__)

  laws "dispatch" do
    cutoff(&Enumerable.member?/2)
    cutoff(&Enumerable.reduce/3)

    law(verbs,
      ensures:
        method_atom("GET") === :get and method_atom("POST") === :post and
          method_atom("PUT") === :put and
          method_atom("PATCH") === :patch and method_atom("DELETE") === :delete and
          method_atom("HEAD") === :head and
          method_atom("OPTIONS") === :options and method_atom("TRACE") === :unknown and
          method_atom("get") === :unknown,
      proof: ~LEAN"rfl"
    )

    law(head,
      ensures:
        effective_method(:head, [:get]) === :get and
          effective_method(:head, [:head, :get]) === :head and
          effective_method(:post, [:get]) === :post,
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(strip_api(id, value),
      ensures:
        api_req(%{body: %{"_nex_page_id" => id, "field" => value}}) === %{
          body: %{"field" => value}
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(strip_page(id, value),
      ensures:
        page_req(%{body: %{"_nex_page_id" => id, "field" => value}}) === %{
          body: %{"field" => value}
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(revalidate(time),
      requires: is_integer(time),
      ensures:
        expired_at?({time, nil, nil, nil, nil}, {:revalidate, 60}, time + 60_000) and
          not expired_at?({time, nil, nil, nil, nil}, {:revalidate, 60}, time + 59_999),
      proof: ~LEAN"""
      cases time <;> simp [«revalidate:requires/1»] at requires
      simp [«revalidate:ensures/1», «expired_at?/3»] <;> rfl
      """
    )

    law(implicit_methods,
      ensures:
        allowed([]) === [:options] and allowed([:get]) === [:get, :head, :options] and
          allowed([:head, :get, :post]) === [:get, :post, :head, :options] and
          allowed([:delete]) === [:delete, :options],
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end
end
