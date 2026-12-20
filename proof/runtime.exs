defmodule NexRuntimeSource do
  def tree(file) do
    Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()
  end

  def unguard({:when, _, [call | _]}), do: call
  def unguard(call), do: call

  def body(file, name) do
    tree = tree(file)

    [body] =
      for {kind, _, [head, [do: body]]} when kind in [:def, :defp] <- Macro.prewalker(tree),
          call = unguard(head),
          elem(call, 0) == name,
          do: body

    body
  end

  def define(env, name, args, expr) do
    Code.eval_quoted(
      {:defp, [], [{name, [], Enum.map(args, &Macro.var(&1, nil))}, [do: expr]]},
      [],
      env
    )
  end

  def var(name), do: Macro.var(name, nil)
end

defmodule NexRuntimeDecisionTest do
  use ExUnit.Case
  use Lynx.Case
  import NexRuntimeSource

  {:case, meta, [{{:., _, [_, :parse]}, _, _}, branches]} = body("env", :get_integer)
  define(__ENV__, :integer_result, [:parsed, :default], {:case, meta, [var(:parsed), branches]})

  {:if, meta, [{:=, _, [value, {:get, _, _}]}, branches]} = body("env", :get_boolean)
  define(__ENV__, :boolean_result, [:value, :default], {:if, meta, [value, branches]})

  {:__block__, _, [_, _, {:if, _, [_, [do: _, else: {:||, _, [_, fallback]}]]}]} =
    body("env", :current_env)

  define(__ENV__, :system_env, [:system], quote(do: unquote(var(:system)) || unquote(fallback)))

  {:__block__, _, [{:=, _, [_, default]}, _]} = body("test", :put_csrf)
  define(__ENV__, :csrf_default, [:conn], default)

  {:case, meta, [_, [do: [match, {:->, arrow, [pattern, {:cache_app_module, _, _}]}]]]} =
    body("config", :cached_app_module)

  define(
    __ENV__,
    :module_lookup,
    [:raw, :entry],
    {:case, meta, [var(:entry), [do: [match, {:->, arrow, [pattern, :miss]}]]]}
  )

  {:__block__, _, [_, {:case, meta, [_, [do: [match, {:->, arrow, [pattern, _]}]]]}]} =
    body("middleware", :initialized_plugs)

  define(
    __ENV__,
    :plug_lookup,
    [:plugs, :entry],
    {:case, meta, [var(:entry), [do: [match, {:->, arrow, [pattern, :miss]}]]]}
  )

  {:__block__, _,
   [{:=, _, [_, {:||, _, [_, {{:., _, [_, :get]}, _, [:HOST, host_default]}]}]}, _, options]} =
    body("server", :listener_options)

  define(__ENV__, :host_default, [:env], host_default)
  define(__ENV__, :listener, [:ip, :port], Keyword.replace!(options, :ip, var(:ip)))

  {:__block__, _, [_, {sid, put}]} = body("endpoint", :get)
  define(__ENV__, :import_cookie, [:sid, :session, :conn], {sid, put})
  {{:., _, [_, :put]}, _, [_, _, delete, _]} = body("endpoint", :put)
  define(__ENV__, :export_cookie, [:session], delete)

  {:with, meta,
   [
     {:<-, m1, [p1, {:safe_to_existing_atom, _, _}]},
     {:<-, m2, [true, {{:., _, [_, :ensure_loaded?]}, _, _}]},
     branches
   ]} = body("utils", :safe_to_existing_module)

  define(
    __ENV__,
    :module_result,
    [:resolved, :loaded],
    {:with, meta, [{:<-, m1, [p1, var(:resolved)]}, {:<-, m2, [true, var(:loaded)]}, branches]}
  )

  # Keep both asset heads, including the original guard and pass-through clause.
  [{:defp, meta, [head, _]}, fallback] =
    for {:defp, _, [call, _]} = clause <- Macro.prewalker(tree("endpoint")),
        elem(unguard(call), 0) == :assets,
        do: clause

  Code.eval_quoted(
    {:defp, meta, [head, [do: quote(do: {:asset, unquote(var(:conn))})]]},
    [],
    __ENV__
  )

  Code.eval_quoted(fallback, [], __ENV__)

  {:__block__, _, [validation, _, _, _, endpoint, _, _]} = body("supervisor", :init)
  {:if, _, [condition, [do: {{:., _, [_, :validate!]}, _, []}]]} = validation
  {:==, m, [{{:., _, [_, :state_node]}, _, []}, mode]} = condition
  define(__ENV__, :needs_validation, [:node], {:==, m, [var(:node), mode]})

  {:unless, m,
   [
     {{:., _, [_, :get_env]}, _, [:nex_core, {:__aliases__, _, [:Nex, :Endpoint]}]},
     [do: {{:., _, [_, :put_env]}, _, [:nex_core, key, default]}]
   ]} = endpoint

  define(
    __ENV__,
    :endpoint_write,
    [:existing],
    {:unless, m, [var(:existing), [do: {key, default}]]}
  )

  [
    {:defp, _,
     [{:parse_request, _, _}, [do: _, rescue: [{:->, _, [[{:in, m, [_, errors]}], handler]}]]]}
  ] =
    for {:defp, _, _} = clause <- Macro.prewalker(tree("router")), do: clause

  define(__ENV__, :rescued, [:type], {:in, m, [var(:type), errors]})

  {:__block__, _,
   [
     _,
     {:|>, _,
      [
        {{:., _, [_, :send_error_page]}, _,
         [conn, status, {{:., _, [_, :reason_phrase]}, _, [{:status, _, _}]}, details]},
        {:halt, _, []}
      ]}
   ]} = handler

  define(__ENV__, :error_args, [:conn, :status, :phrase], [conn, status, var(:phrase), details])

  laws "runtime decisions" do
    cutoff(Exception)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Kernel)
    cutoff(Inspect)

    law(asset_head(extra),
      ensures:
        assets(%{method: "HEAD", path_info: ["nex", "live.js"], extra: extra}, []) ===
          {:asset, %{method: "HEAD", path_info: ["nex", "live.js"], extra: extra}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(asset_post(name),
      ensures:
        assets(%{method: "POST", path_info: ["nex", name]}, []) === %{
          method: "POST",
          path_info: ["nex", name]
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(asset_nested(method, name, tail),
      ensures:
        assets(%{method: method, path_info: ["nex", name, tail]}, []) === %{
          method: method,
          path_info: ["nex", name, tail]
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(validation(opts),
      ensures:
        needs_validation(:mnesia) and not needs_validation(nil) and
          not needs_validation(:node@host) and endpoint_write(nil) === {Nex.Endpoint, []} and
          endpoint_write(http: opts) === nil,
      proof: ~LEAN"rfl"
    )

    law(parser_errors(conn, code, reason),
      ensures:
        rescued(Plug.Parsers.ParseError) and rescued(Plug.Conn.InvalidQueryError) and
          rescued(Plug.Parsers.RequestTooLargeError) and rescued(Plug.Parsers.BadEncodingError) and
          rescued(Plug.Parsers.UnsupportedMediaTypeError) and not rescued(ArgumentError) and
          error_args(conn, code, reason) === [conn, code, reason, nil],
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(full_integer(n, default),
      ensures: integer_result({n, ""}, default) === n,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(partial_integer(n, default),
      ensures: integer_result({n, " "}, default) === default,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(invalid_integer(default),
      ensures: integer_result(:error, default) === default,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(boolean_inputs(default),
      ensures:
        boolean_result("true", default) and boolean_result("1", default) and
          not boolean_result("TRUE", default) and not boolean_result("", default) and
          boolean_result(nil, default) === default,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(system_fallback(name),
      requires: is_binary(name),
      ensures: system_env(nil) === "prod" and system_env(name) === name,
      proof: ~LEAN"""
      cases name <;> simp [«system_fallback:requires/1»] at requires
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(api_exempt(segment),
      ensures: not csrf_default(%{method: "POST", path_info: ["api", segment]}),
      proof: ~LEAN"rfl"
    )

    law(page_mutations(segment),
      ensures:
        csrf_default(%{method: "DELETE", path_info: ["pages", segment]}) and
          csrf_default(%{method: "PATCH", path_info: ["pages", segment]}) and
          csrf_default(%{method: "PUT", path_info: ["pages", segment]}),
      proof: ~LEAN"rfl"
    )

    law(read_exempt(path),
      ensures: not csrf_default(%{method: "GET", path_info: path}),
      proof: ~LEAN"rfl"
    )

    law(module_hit(value),
      ensures: module_lookup(:app, {:app, value}) === value,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(module_miss(value),
      ensures: module_lookup(:new, {:old, value}) === :miss,
      proof: ~LEAN"rfl"
    )

    law(plug_hit(value),
      ensures: plug_lookup([:a, :b], {[:a, :b], value}) === value,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(plug_order(value),
      ensures: plug_lookup([:a, :b], {[:b, :a], value}) === :miss,
      proof: ~LEAN"rfl"
    )

    law(listener_contract(ip, port),
      ensures:
        host_default(:dev) === "localhost" and host_default(:prod) === "0.0.0.0" and
          listener(ip, port) === [
            plug: Nex.Endpoint,
            ip: ip,
            port: port,
            thousand_island_options: [read_timeout: 300_000]
          ],
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(cookie_read(id, stale, cookie, other),
      ensures:
        import_cookie(id, %{"nex_cookie" => stale, "other" => other}, %{
          cookies: %{"_nex_session" => cookie}
        }) === {id, %{"nex_cookie" => cookie, "other" => other}},
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(cookie_write(cookie, other),
      ensures: export_cookie(%{"nex_cookie" => cookie, "other" => other}) === %{"other" => other},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(loaded_module(mod),
      ensures: module_result({:ok, mod}, true) === {:ok, mod},
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(unavailable_module(mod, loaded),
      ensures:
        module_result({:ok, mod}, false) === :error and module_result(:error, loaded) === :error,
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
