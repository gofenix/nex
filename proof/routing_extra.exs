defmodule NexExtraRoutingTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  routes = source.("route_discovery")

  for form <- routes do
    case form do
      {:@, _, [{:priority, _, _}]} ->
        Code.eval_quoted(form, [], __ENV__)

      {:defp, _, [{:resolved_route, _, [{{:unresolved, _}, _}, _]}, _]} ->
        :ok

      {:defp, _, [head, _]} ->
        call =
          case head do
            {:when, _, [call | _]} -> call
            call -> call
          end

        if elem(call, 0) in [:route_priority, :match_pattern, :resolve_dynamic, :resolved_route],
          do: Code.eval_quoted(form, [], __ENV__)

      _ ->
        :ok
    end
  end

  [{:defp, _, [_, [do: {:__block__, _, lookup}]]}] =
    Enum.filter(routes, &match?({:defp, _, [{:lookup, _, _}, _]}, &1))

  {:case, _, [{:static_map, _, _}, _]} = decision = List.last(lookup)
  args = Enum.map([:static_map, :dynamic_list, :path], &Macro.var(&1, nil))
  Code.eval_quoted({:defp, [], [{:choose, [], args}, [do: decision]]}, [], __ENV__)

  laws "ordered route dispatch" do
    law(static_over_dynamic(handlers, other),
      ensures:
        choose(
          %{["users", "new"] => {:new, handlers}},
          [{[static: "users", dynamic: "id"], {:show, other}}],
          ["users", "new"]
        ) === {:ok, :new, %{}, handlers},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(first_match(id, handlers, other),
      ensures:
        choose(
          %{},
          [
            {[static: "users", dynamic: "id"], {:show, handlers}},
            {[static: "users", catchall: "rest"], {:fallback, other}}
          ],
          ["users", id]
        ) === {:ok, :show, %{"id" => id}, handlers},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(skip_miss(id, handlers, other),
      ensures:
        choose(
          %{},
          [
            {[static: "posts", dynamic: "id"], {:posts, other}},
            {[static: "users", dynamic: "id"], {:show, handlers}}
          ],
          ["users", id]
        ) === {:ok, :show, %{"id" => id}, handlers},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(disjoint_order(id, users, posts),
      ensures:
        choose(
          %{},
          [
            {[static: "users", dynamic: "id"], {:show, users}},
            {[static: "posts", dynamic: "id"], {:posts, posts}}
          ],
          ["users", id]
        ) ===
          choose(
            %{},
            [
              {[static: "posts", dynamic: "id"], {:posts, posts}},
              {[static: "users", dynamic: "id"], {:show, users}}
            ],
            ["users", id]
          ),
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(nested_capture(user, post),
      ensures:
        choose(
          %{},
          [{[static: "users", dynamic: "user", static: "posts", dynamic: "id"], {:show, []}}],
          ["users", user, "posts", post]
        ) === {:ok, :show, %{"user" => user, "id" => post}, []},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(no_partial_match(user, extra),
      ensures:
        choose(%{}, [{[static: "users", dynamic: "id"], {:show, []}}], ["users", user, extra]) ===
          :error,
      proof: ~LEAN"rfl"
    )
  end

  defp rank(a, b, x, y), do: route_priority(%{pattern: [{a, x}, {b, y}], segment_count: 2})

  laws "nested priority" do
    cutoff(&Enumerable.reduce/3)

    law(nested(x, y),
      ensures:
        rank(:static, :static, x, y) < rank(:static, :dynamic, x, y) and
          rank(:static, :dynamic, x, y) < rank(:static, :catchall, x, y) and
          rank(:static, :catchall, x, y) < rank(:static, :optional_catchall, x, y) and
          rank(:static, :optional_catchall, x, y) < rank(:dynamic, :static, x, y),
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

defmodule NexProofPlug do
  use Lynx.Recorder
  def call(conn, {halt, value}), do: %{conn | halted: halt, resp_body: [value | conn.resp_body]}
end

defmodule NexPipelineProofTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/middleware.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [{:run_plugs, _, _}, _]} = clause <- body,
      do: Code.eval_quoted(clause, [], __ENV__)

  laws "initialized plugs" do
    dynamic(&NexProofPlug.call/2)

    law(stops(a, b, c),
      ensures:
        run_plugs(%{__struct__: Plug.Conn, halted: false, resp_body: []}, [
          {NexProofPlug, {false, a}},
          {NexProofPlug, {true, b}},
          {NexProofPlug, {false, c}}
        ]) === %{__struct__: Plug.Conn, halted: true, resp_body: [b, a]},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end

defmodule NexMoreRequestTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/req.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [head, _]} = form <- body do
    call =
      case head do
        {:when, _, [call | _]} -> call
        call -> call
      end

    if elem(call, 0) in [:merge_query, :body_params],
      do: Code.eval_quoted(form, [], __ENV__)
  end

  [{:def, _, [_, [do: {:__block__, _, [_, _, fields]}]]}] =
    Enum.filter(body, &match?({:def, _, [{:from_plug_conn, _, _}, _]}, &1))

  {:%, _, [{:__MODULE__, _, _}, {:%{}, _, entries}]} = fields
  projections = Enum.map([:query, :body, :cookies, :private], &Keyword.fetch!(entries, &1))
  args = Enum.map([:conn, :query, :path_params], &Macro.var(&1, nil))

  Code.eval_quoted(
    {:defp, [], [{:build, [], args}, [do: {:{}, [], projections}]]},
    [],
    __ENV__
  )

  laws "request separation" do
    law(separate(path, value, cookie, private, query),
      requires: is_binary(path),
      ensures:
        build(
          %{
            method: "POST",
            request_path: "/",
            req_headers: [],
            cookies: %{"id" => cookie},
            body_params: %{"id" => value},
            private: private
          },
          %{"id" => query},
          %{"id" => path}
        ) === {%{"id" => path}, %{"id" => value}, %{"id" => cookie}, private},
      proof: ~LEAN"""
      cases path <;> simp [«separate:requires/5»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end

defmodule NexActionBoundaryTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  for {:defp, _, [head, _]} = function <- source.("signature") do
    case head do
      {:explicit?, _, _} -> Code.eval_quoted(function, [], __ENV__)
      {:when, _, [{:explicit?, _, _}, _]} -> Code.eval_quoted(function, [], __ENV__)
      _ -> :ok
    end
  end

  [{:def, _, [{:when, _, [_, gate]}, _]}] =
    Enum.filter(
      source.("handler/page"),
      &match?({:def, _, [{:when, _, [{:handle, _, _}, _]}, _]}, &1)
    )

  Code.eval_quoted(
    {:defp, [], [{:write?, [], [Macro.var(:method, nil)]}, [do: gate]]},
    [],
    __ENV__
  )

  # Connect the live-page inventory entry to the actual runtime action membership check.
  {_, [live]} =
    Macro.prewalk(source.("check"), [], fn
      {:->, _, [[{:when, _, [:pages, {{:., _, [{:info, _, _}, :live?]}, _, []}]}], result]} = node,
      acc ->
        {node, [result | acc]}

      node, acc ->
        {node, acc}
    end)

  {_, [membership]} =
    Macro.prewalk(source.("route_discovery"), [], fn
      {:<-, _, [true, {:in, _, [{:action, _, _}, {:handlers, _, _}]} = test]} = node, acc ->
        {node, [test | acc]}

      node, acc ->
        {node, acc}
    end)

  for {name, params, body} <- [
        {:live_entry, [:base, :segments], live},
        {:registered?, [:action, :handlers], membership}
      ] do
    args = Enum.map(params, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: body]]}, [], __ENV__)
  end

  laws "live pages reject every HTTP action" do
    cutoff(&Enumerable.member?/2)

    law(no_action(action, file, module),
      ensures:
        registered?(action, live_entry(%{file: file, module: module}, "users").actions) === false,
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end

  laws "registration and method gate" do
    law(request_marker(meta, fields),
      ensures:
        explicit?({:req, meta, nil}) and explicit?({:_req, meta, nil}) and
          explicit?({:%, meta, [{:__aliases__, meta, [:Nex, :Req]}, fields]}) and
          not explicit?({:state, meta, nil}) and not explicit?({:request, meta, nil}),
      proof: ~LEAN"rfl"
    )

    law(write_protection(method),
      requires: is_atom(method),
      ensures: write?(method) === Nex.CSRF.protected_method?(method),
      proof: ~LEAN"""
      cases method <;> simp [«write_protection:requires/1»] at requires
      rename_i name
      by_cases hp : name = "post" <;> by_cases hu : name = "put" <;>
        by_cases ha : name = "patch" <;> by_cases hd : name = "delete" <;>
        simp [«write_protection:ensures/1», «write?/1», Elixir.Nex.CSRF.«protected_method?/1», hp, hu, ha, hd] <;> rfl
      """
    )

    cutoff(&String.downcase/1)
  end
end
