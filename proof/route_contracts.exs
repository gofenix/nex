defmodule NexRouteContractsTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  # Select exactly one production expression. Ambiguous or missing matches fail compilation.
  one = fn source, match ->
    {_, [expr]} =
      Macro.prewalk(source, [], fn ast, acc ->
        if match.(ast), do: {ast, [ast | acc]}, else: {ast, acc}
      end)

    expr
  end

  lift = fn name, args, expr ->
    params = Enum.map(args, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], params}, [do: expr]]}, [], __ENV__)
  end

  routes = source.("nex/route_discovery")
  req = source.("nex/req")
  static = source.("nex/static")
  reload = source.("nex/reloader")

  for form <- routes ++ req ++ reload do
    case form do
      {:@, _, [{name, _, _}]} when name in [:priority, :changes, :removals] ->
        Code.eval_quoted(form, [], __ENV__)

      {:defp, _, [head, _]} ->
        call =
          case head do
            {:when, _, [call | _]} -> call
            call -> call
          end

        if elem(call, 0) in [:route_priority, :match_pattern, :merge_query, :body_params],
          do: Code.eval_quoted(form, [], __ENV__)

      _ ->
        :ok
    end
  end

  defp priority(pattern), do: route_priority(%{pattern: pattern, segment_count: length(pattern)})

  laws "overlapping routes" do
    cutoff(&Enumerable.reduce/3)

    law(terminal(a, b, c),
      ensures:
        priority(dynamic: a, static: b) < priority(dynamic: a, static: b, optional_catchall: c) and
          priority(dynamic: a, static: b, optional_catchall: c) < priority(dynamic: a, dynamic: b) and
          priority(dynamic: a, dynamic: b) < priority(catchall: c),
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(ambiguous_names(a, b, c, d),
      ensures:
        priority(static: a, dynamic: b, catchall: c) ===
          priority(static: d, dynamic: c, catchall: b),
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(overlap(id, extra, rest),
      ensures:
        match_pattern(
          [dynamic: "id", static: "edit", optional_catchall: "more"],
          [id, "edit", extra | rest],
          %{}
        ) === {:ok, %{"id" => id, "more" => [extra | rest]}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(duplicate(id, rest),
      ensures:
        match_pattern([dynamic: "id", optional_catchall: "id"], [id | rest], %{}) === :error,
      proof: ~LEAN"rfl"
    )
  end

  # Lift the reducer that restores repeated values after Plug has decoded the query.
  {:|>, _, [_, {{:., _, [_, :reduce]}, _, [_, reducer]}]} =
    one.(req, &match?({:|>, _, [_, {{:., _, [_, :reduce]}, _, _}]}, &1))

  lift.(
    :restore,
    [:pair, :query],
    {{:., [], [reducer]}, [], [Macro.var(:pair, nil), Macro.var(:query, nil)]}
  )

  laws "query repetition and path precedence" do
    law(no_body(first, rest, method),
      ensures:
        body_params([first | rest], method) === nil and
          body_params(%Plug.Conn.Unfetched{aspect: :body_params}, method) === nil and
          body_params(%{}, "DELETE") === nil,
      proof: ~LEAN"rfl"
    )

    law(array_body(first, rest, method),
      ensures: body_params(%{"_json" => [first | rest]}, method) === %{"_json" => [first | rest]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(ordered(a, b, tail, other),
      ensures:
        restore({"id", [a, b | tail]}, %{"id" => "last", "tag" => other}) === %{
          "id" => [a, b | tail],
          "tag" => other
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(brackets(a, b, nested),
      ensures:
        restore({"id", [a, b]}, %{"id" => %{"child" => nested}}) === %{
          "id" => %{"child" => nested}
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(single(value, query),
      ensures: restore({"id", [value]}, query) === query,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(path_wins(a, b, tag, path),
      requires: is_binary(path),
      ensures:
        merge_query(restore({"id", [a, b]}, %{"id" => "last", "tag" => tag}), %{"id" => path}) ===
          %{"id" => path, "tag" => tag},
      proof: ~LEAN"""
      cases path <;> simp [«path_wins:requires/4»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  {:=, _, [_, request]} = one.(static, &match?({:=, _, [{:req, _, _}, {:%, _, _}]}, &1))
  lift.(:static_request, [:params, :path], request)

  {:case, _, [_, arms]} =
    one.(static, &match?({:case, _, [{{:., _, [:ets, :lookup]}, _, _}, _]}, &1))

  lift.(:latest, [:rows, :built], {:case, [], [Macro.var(:rows, nil), arms]})

  defp fields(%Nex.Req{} = r),
    do: {r.query, r.path, r.method, r.body, r.cookies, r.headers, r.private}

  laws "static page inputs" do
    law(stateless(params, path),
      ensures: fields(static_request(params, path)) === {params, path, "GET", nil, %{}, %{}, %{}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(refreshed(key, updated, built),
      ensures: latest([{key, updated}], built) === updated,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(cold(built),
      ensures: latest([], built) === built,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end

  # Pass the generated constants as explicit inputs to the two emitted clauses.
  build = source.("mix/tasks/nex.build")

  for type <- [:pages, :api] do
    {:def, _,
     [
       head,
       [
         do:
           {:unquote, _, [{{:., _, [{:__aliases__, _, [:Macro]}, :escape]}, _, [{field, _, _}]}]}
       ]
     ]} =
      one.(build, &match?({:def, _, [{:routes, _, [^type]}, _]}, &1))

    args = Enum.map([:pages, :api], fn k -> Macro.var(if(k == field, do: k, else: :_), nil) end)

    Code.eval_quoted(
      {:defp, [],
       [
         put_elem(head, 2, elem(head, 2) ++ args),
         [do: Macro.var(field, nil)]
       ]},
      [],
      __ENV__
    )
  end

  for {attr, fun} <- [changes: :changed?, removals: :removed?] do
    expr =
      one.(
        reload,
        &match?(
          {{:., _, [_, :any?]}, _, [_, {:&, _, [{:in, _, [_, {:@, _, [{^attr, _, _}]}]}]}]},
          &1
        )
      )

    lift.(fun, [:events], expr)
  end

  laws "generated manifest and reload filters" do
    cutoff(&Enumerable.reduce/3)

    law(manifest(pages, api),
      ensures: {routes(:pages, pages, api), routes(:api, pages, api)} === {pages, api},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(removed(tail),
      ensures:
        changed?([:deleted | tail]) and removed?([:deleted | tail]) and
          changed?([:removed | tail]) and removed?([:removed | tail]) and
          changed?([:moved_from | tail]) and removed?([:moved_from | tail]) and
          changed?([:renamed | tail]) and removed?([:renamed | tail]),
      proof: ~LEAN"""
      refine ⟨12, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(updates(tail),
      ensures:
        changed?([:modified | tail]) and changed?([:created | tail]) and
          changed?([:moved_to | tail]) and not removed?([:modified, :created, :moved_to]),
      proof: ~LEAN"""
      refine ⟨12, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end

  {:=, _, [_, method]} =
    one.(source.("nex/handler/api"), &match?({:=, _, [{:method, _, _}, {:if, _, _}]}, &1))

  lift.(:effective, [:method, :methods], method)

  laws "HTTP callbacks" do
    cutoff(&Enumerable.member?/2)

    law(explicit(tail),
      ensures:
        effective(:head, [:head | tail]) === :head and
          effective(:head, [:get, :head | tail]) === :head,
      proof: ~LEAN"exact ⟨8, fun _ _ => rfl⟩"
    )

    law(untouched(methods),
      ensures:
        effective(:get, methods) === :get and effective(:post, methods) === :post and
          effective(:delete, methods) === :delete and effective(:put, methods) === :put and
          effective(:patch, methods) === :patch and effective(:options, methods) === :options,
      proof: ~LEAN"exact ⟨8, fun _ _ => rfl⟩"
    )
  end

  signature = source.("nex/signature")

  for {:defp, _, [head, _]} = form <- signature do
    call =
      case head do
        {:when, _, [call | _]} -> call
        call -> call
      end

    if elem(call, 0) in [
         :match_guard,
         :bind,
         :condition,
         :coverage_result,
         :field,
         :equal?,
         :value,
         :kind,
         :combine,
         :negate
       ],
       do: Code.eval_quoted(form, [], __ENV__)
  end

  # The single-method step from coverage/2, before Enum.reduce_while advances.
  {{:., _, [_, :reduce_while]}, _, [_, :ok, callback]} =
    one.(signature, &match?({{:., _, [_, :reduce_while]}, _, [{:methods, _, _}, :ok, _]}, &1))

  lift.(
    :step,
    [:clauses, :method, :status],
    {{:., [], [callback]}, [], [Macro.var(:method, nil), Macro.var(:status, nil)]}
  )

  defp partial(meta, k),
    do: %{args: [{:%{}, meta, [body: {:%{}, meta, [{k, {:_, meta, nil}}]}]}], guard: true}

  defp fallback(meta), do: %{args: [{:_, meta, nil}], guard: true}

  defp only_get(meta) do
    arg = {:req, meta, nil}
    method = {{:., meta, [arg, :method]}, meta, []}
    %{args: [arg], guard: {:===, meta, [method, "GET"]}}
  end

  laws "request coverage" do
    cutoff(&Enum.at/2)
    cutoff(&Enumerable.reduce/3)
    cutoff(&Enumerable.member?/2)

    law(rejected(meta, status),
      ensures: step([only_get(meta)], "HEAD", status) === {:halt, :error},
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(fallback_covers(meta, k, status),
      ensures: step([partial(meta, k), fallback(meta)], "POST", status) === {:cont, status},
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(partial_warns(meta, k),
      ensures: match_guard(partial(meta, k), "POST") === :unknown,
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end

  # Preserve the list protocol used by reduce_while and the real Enum.at warning path.
  laws "public method coverage" do
    cutoff(&Enum.take_every_list/3)
    cutoff(&IO.warn/1)
    cutoff(&Kernel.inspect/1)
    cutoff_impls(Enumerable, except: [List])

    law(all_covered(meta, k),
      ensures:
        Nex.Signature.coverage([partial(meta, k), fallback(meta)], [
          "POST",
          "PUT",
          "PATCH",
          "DELETE"
        ]) === :ok,
      proof: ~LEAN"""
      refine ⟨48, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(head_uncovered(meta),
      ensures: Nex.Signature.coverage([only_get(meta)], ["GET", "HEAD"]) === :error,
      proof: ~LEAN"""
      refine ⟨48, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(warns(meta, k),
      ensures:
        Nex.Signature.coverage([partial(meta, k)], ["POST", "PUT"]) ===
          {:unknown, partial(meta, k)},
      proof: ~LEAN"""
      refine ⟨48, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  # Replace only the wall clock read with a quantified integer.
  for {:defp, _, [{:expired?, _, args}, [do: expr]]} <- static do
    now = Macro.var(:now, nil)

    {body, count} =
      Macro.prewalk(expr, 0, fn
        {{:., _, [{:__aliases__, _, [:System]}, :system_time]}, _, [:millisecond]}, n ->
          {now, n + 1}

        ast, n ->
          {ast, n}
      end)

    clock =
      case {args, count} do
        {[_, :static], 0} -> Macro.var(:_, nil)
        {[_, {:revalidate, _}], 1} -> now
      end

    Code.eval_quoted({:defp, [], [{:expires, [], args ++ [clock]}, [do: body]]}, [], __ENV__)
  end

  laws "cache lifetime" do
    law(deadline(time, seconds, now),
      requires: is_integer(time) and is_integer(seconds) and is_integer(now) and seconds > 0,
      ensures:
        expires({time, nil, nil, nil, nil}, {:revalidate, seconds}, now) ===
          now - time >= 1000 * seconds,
      proof: ~LEAN"""
      cases time <;> simp [«deadline:requires/3»] at requires
      cases seconds <;> simp at requires
      cases now <;> simp at requires
      simp [«deadline:ensures/3», «expires/3»]
      split <;> split <;> first | rfl | omega
      """
    )

    law(permanent(entry, clock), ensures: not expires(entry, :static, clock), proof: ~LEAN"rfl")
  end

  [generator, fallback] =
    Enum.filter(source.("nex/handler"), fn
      {:for, _, [_, [do: {:defp, _, [{:method_atom, _, _}, _]}]]} -> true
      {:defp, _, [{:method_atom, _, _}, _]} -> true
      _ -> false
    end)

  Code.eval_quoted(generator, [], __ENV__)
  Code.eval_quoted(fallback, [], __ENV__)

  laws "method vocabulary" do
    law(recognized(raw),
      requires: method_atom(raw) !== :unknown,
      ensures: raw in ~w(GET POST PUT PATCH DELETE HEAD OPTIONS),
      proof: ~LEAN"""
      unfold «recognized:requires/1» «method_atom/1» at requires
      split at requires <;> try rfl
      change Except.ok Lynx.Term.false = (Except.ok Lynx.Term.true : Except Lynx.Exception Lynx.Term) at requires
      simp [Lynx.Term.false, Lynx.Term.true] at requires
      """
    )

    law(closed(raw),
      ensures:
        method_atom(raw) in [:get, :post, :put, :delete, :patch, :options, :head, :unknown],
      proof: ~LEAN"""
      unfold «closed:ensures/1» «method_atom/1»
      split <;> rfl
      """
    )
  end
end
