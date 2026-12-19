defmodule NexRoutesLiftTest do
  use ExUnit.Case
  use Lynx.Case

  for {file, names} <- [
        {"route_discovery", [:match_pattern, :route_cache_key?]},
        {"req", [:merge_query, :body_params]},
        {"navigation", [:asset_type]},
        {"check", [:reserved_path?]},
        {"static", [:expired?]}
      ] do
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    for {:defp, _, [head, _]} = form <- body do
      fun =
        case head do
          {:when, _, [call | _]} -> elem(call, 0)
          call -> elem(call, 0)
        end

      if fun in names, do: Code.eval_quoted(form, [], __ENV__)
    end
  end

  laws "local route and request branches" do
    cutoff(&System.system_time/1)

    law(static_never_expires(entry),
      ensures: expired?(entry, :static) === false,
      proof: ~LEAN"rfl"
    )

    law(reserved(tail),
      ensures:
        reserved_path?([{:static, "api"} | tail]) and reserved_path?([{:static, "ws"} | tail]) and
          reserved_path?([{:static, "static"} | tail]) and
          not reserved_path?([{:dynamic, "api"} | tail]),
      proof: ~LEAN"rfl"
    )

    law(reload_paths,
      ensures:
        reserved_path?(static: "nex", static: "live-reload") and
          reserved_path?(static: "nex", static: "live-reload-ws") and
          not reserved_path?(static: "nex", static: "other"),
      proof: ~LEAN"rfl"
    )

    law(catchall(first, rest),
      ensures:
        match_pattern([{:catchall, "path"}], [first | rest], %{}) ===
          {:ok, %{"path" => [first | rest]}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(no_path_parameters(query),
      ensures: merge_query(query, %{}) === query,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(nonempty_body(method, value),
      ensures: body_params(%{"id" => value}, method) === %{"id" => value},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(collision(query, path),
      requires: is_binary(path),
      ensures: merge_query(%{"id" => query}, %{"id" => path}) === %{"id" => path},
      proof: ~LEAN"""
      cases path <;> simp [«collision:requires/2»] at requires
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(empty_body,
      ensures:
        body_params(%{}, "GET") === nil and body_params(%{}, "DELETE") === nil and
          body_params(%{}, "HEAD") === nil and body_params(%{}, "OPTIONS") === nil and
          body_params(%{}, "POST") === %{} and body_params(%{}, "PUT") === %{} and
          body_params(%{}, "PATCH") === %{},
      proof: ~LEAN"""
      rfl
      """
    )

    law(unfetched(method),
      ensures: body_params(%Plug.Conn.Unfetched{aspect: :body_params}, method) === nil,
      proof: ~LEAN"""
      rfl
      """
    )

    law(dynamic_capture(value),
      ensures: match_pattern([{:dynamic, "id"}], [value], %{}) === {:ok, %{"id" => value}},
      proof: ~LEAN"""
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(reject_duplicate(first, second),
      ensures:
        match_pattern([{:dynamic, "id"}, {:dynamic, "id"}], [first, second], %{}) === :error,
      proof: ~LEAN"""
      rfl
      """
    )

    law(catchall_requires_one(name),
      ensures: match_pattern([{:catchall, name}], [], %{}) === :error,
      proof: ~LEAN"""
      rfl
      """
    )

    law(optional_root,
      ensures: match_pattern([{:optional_catchall, "path"}], [], %{}) === {:ok, %{"path" => []}},
      proof: ~LEAN"""
      rfl
      """
    )

    law(cache(key, app, kind),
      ensures:
        route_cache_key?({:nex_routes_compiled, key, app, kind}) and
          route_cache_key?({:nex_routes_discovered, key, app, kind}) and
          route_cache_key?({:nex_routes_module, key}) and
          route_cache_key?({:nex_layout_cache, key}),
      proof: ~LEAN"""
      rfl
      """
    )

    law(assets,
      ensures:
        asset_type(".js") === "script" and asset_type(".css") === "style" and
          asset_type(".jpg") === "image" and asset_type(".ex") === nil,
      proof: ~LEAN"""
      rfl
      """
    )
  end
end

defmodule NexRequestProofTest do
  use ExUnit.Case
  use Lynx.Case

  laws "request" do
    law(page(path, query),
      ensures:
        Nex.Page.request(%{"nex_path" => path, "nex_query" => query}) === %Nex.Req{
          path: path,
          query: query,
          method: "GET",
          headers: %{},
          cookies: %{},
          private: %{}
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(defaults(secret),
      ensures:
        Nex.Page.request(%{"cookie" => secret}) === %Nex.Req{
          path: "/",
          query: %{},
          method: "GET",
          headers: %{},
          cookies: %{},
          private: %{}
        },
      proof: ~LEAN"rfl"
    )
  end

  laws "middleware" do
    cutoff(Nex.Config)
    cutoff(&Nex.Middleware.initialized_plugs/1)
    cutoff(&Nex.Middleware.run_plugs/2)

    law(halted(body),
      ensures:
        Nex.Middleware.run(%{__struct__: Plug.Conn, halted: true, resp_body: body}) === %{
          __struct__: Plug.Conn,
          halted: true,
          resp_body: body
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end

  laws "classification" do
    law(api,
      ensures:
        Nex.RouteDiscovery.api_methods() === [:get, :post, :put, :patch, :delete, :head, :options],
      proof: ~LEAN"rfl"
    )

    law(variable(name),
      requires: is_atom(name),
      ensures:
        Nex.Signature.helper?(%{args: [{name, [], nil}]}) === (name !== :req and name !== :_req),
      proof: ~LEAN"""
      cases name <;> simp [«variable:requires/1»] at requires
      rename_i n
      by_cases hr : n = "req" <;> by_cases hu : n = "_req" <;>
        simp [«variable:ensures/1», Elixir.Nex.Signature.«helper?/1», Lynx.Term.getMapKeys, Erlang.erlang.«=/=/2», Erlang.erlang.«=:=/2», hr, hu] <;> rfl
      """
    )
  end
end

defmodule NexMatcherTest do
  use ExUnit.Case
  use Lynx.Case

  laws "filename" do
    cutoff(&Enum.any?/2)
    cutoff(&IO.warn/1)

    law(filecheck,
      ensures:
        Nex.RouteDiscovery.reserved_file?("_draft.ex") and
          Nex.RouteDiscovery.reserved_file?("404.ex") and
          Nex.RouteDiscovery.reserved_file?("500.ex") and
          not Nex.RouteDiscovery.reserved_file?("post.ex"),
      proof: ~LEAN"rfl"
    )
  end

  laws "matcher" do
    cutoff(&Enum.join/2)
    cutoff(&Enumerable.reduce/3)

    law(mismatch(app, prefix),
      ensures:
        Nex.RouteDiscovery.match_route([%{pattern: [{:static, "a"}]}], ["b"], app, prefix) ===
          :error,
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end
end

defmodule NexPriorityProofTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    File.read!(Path.expand("../framework/lib/nex/route_discovery.ex", __DIR__))
    |> Code.string_to_quoted!()

  [attr, fun] =
    Enum.filter(body, fn
      {:@, _, [{:priority, _, _}]} -> true
      {:defp, _, [{:route_priority, _, _}, _]} -> true
      _ -> false
    end)

  Code.eval_quoted(attr, [], __ENV__)
  Code.eval_quoted(fun, [], __ENV__)
  defp priority(kind, value), do: route_priority(%{pattern: [{kind, value}], segment_count: 1})

  laws "segment order" do
    cutoff(&Enumerable.reduce/3)

    law(order(value),
      ensures:
        priority(:static, value) < priority(:dynamic, value) and
          priority(:dynamic, value) < priority(:catchall, value) and
          priority(:catchall, value) < priority(:optional_catchall, value),
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end
end
