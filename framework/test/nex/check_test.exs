defmodule Nex.CheckTest do
  use ExUnit.Case, async: false
  import ExUnit.CaptureIO

  setup do
    src = Path.join(System.tmp_dir!(), "nex-check-#{System.unique_integer([:positive])}")
    File.mkdir_p!(src)
    on_exit(fn -> File.rm_rf!(src) end)
    %{src: src}
  end

  test "reports native form actions and API routes", %{src: src} do
    index =
      write(src, "pages/index.ex", ~S'''
      defmodule Demo.Pages.Index do
        use Nex
        def mount(%Nex.Req{} = _req), do: %{status: :empty}
        def render(_assigns), do: ~S(<form method="post" action="/save"></form>)
        def save(_req), do: Nex.empty()
        defp private(_req), do: Nex.empty()
      end
      ''')

    write(src, "pages/users/[id].ex", """
    defmodule Demo.Pages.Users.Id do
      def render(_assigns), do: "User"
      def save(_req), do: Nex.empty()
    end
    """)

    api =
      write(src, "api/users/[id].ex", """
      defmodule Demo.Api.Users.Id do
        def get(_req), do: Nex.empty()
        def patch(_req), do: Nex.empty()
      end
      """)

    for file <- ["_app", "_document", "404", "500"] do
      write(src, "pages/#{file}.ex", "# Reserved page")
    end

    assert %{ok: true, issues: [], routes: routes} = check(src)

    assert %{path: "/", file: index, module: "Demo.Pages.Index", actions: ["save"]} in routes.pages

    assert routes.api == [
             %{
               path: "/api/users/[id]",
               file: api,
               module: "Demo.Api.Users.Id",
               methods: ["GET", "PATCH"]
             }
           ]
  end

  test "live events never become HTTP actions in source or build inventories", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      use Nex.Page
      def mount(), do: %{count: 0}
      def render(), do: "Counter"
      def increment(state), do: %{count: state.count + 1}
      def save(params, state), do: Map.merge(state, params)
      def reset(req), do: req
    end
    """)

    write(src, "pages/other.ex", """
    defmodule Demo.Pages.Other do
      alias Nex.Page, as: Interactive
      use Interactive
      def mount(%Nex.Req{} = req), do: req.query
      def render(assigns), do: assigns
      def save(%{"value" => value}), do: %{value: value}
    end
    """)

    assert {%{ok: true, issues: [], routes: routes}, inventory} =
             Nex.Check.analyze(src_path: src, app_module: Demo)

    assert [%{actions: []}, %{actions: []}] = routes.pages
    assert inventory.pages == Nex.Check.inventory(src, "Demo", :pages)
    assert Enum.map(inventory.pages, & &1.entry) == routes.pages
  end

  test "only ordinary pages support static generation and revalidation", %{src: src} do
    for mode <- [":static", "{:revalidate, 60}"] do
      for {name, base} <- [{"Live", "Nex.Page"}, {"Plain", "Nex"}] do
        write(src, "pages/#{String.downcase(name)}.ex", """
        defmodule Demo.Pages.#{name} do
          use #{base}
          def render_mode(), do: #{mode}
          def render(_assigns), do: "Page"
        end
        """)
      end

      assert %{ok: false, issues: [%{code: :invalid_render_mode, file: file}]} = check(src)
      assert Path.basename(file) == "live.ex"
    end
  end

  test "native LiveView callbacks stay out of the HTTP action list", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      use Nex.Page
      def mount(_params, _session, socket), do: {:ok, socket}
      def render(_assigns), do: ""
      def handle_event(_event, _params, socket), do: {:noreply, socket}
    end
    """)

    assert %{ok: true, issues: [], routes: %{pages: [%{actions: []}]}} = check(src)
  end

  test "live pages still validate callback arguments", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      use Nex.Page
      def mount(:bad), do: %{}
      def render(:bad), do: ""
    end
    """)

    assert Enum.map(check(src).issues, & &1.code) == [
             :invalid_mount_signature,
             :invalid_render_signature
           ]
  end

  test "rejects duplicate routes, missing render, old mount patterns, and API arity", %{src: src} do
    id =
      write(src, "pages/users/[id].ex", """
      defmodule Demo.Pages.Users.Id do
        def mount(%{"id" => id} = _params), do: %{id: id}
      end
      """)

    slug =
      write(src, "pages/users/[slug].ex", """
      defmodule Demo.Pages.Users.Slug do
        def render(_assigns), do: "User"
      end
      """)

    api =
      write(src, "api/items.ex", ~S'''
      defmodule Demo.Api.Items do
        def get, do: Nex.empty()
        def post(_req, _opts), do: Nex.empty()
        def delete(_req \\ nil), do: Nex.empty()
      end
      ''')

    assert %{ok: false, issues: issues} = check(src)

    assert Enum.map(issues, &{&1.file, &1.line, &1.code}) == [
             {api, 2, :invalid_api_arity},
             {api, 3, :invalid_api_arity},
             {api, 4, :invalid_api_arity},
             {id, 2, :invalid_mount_signature},
             {id, nil, :missing_render},
             {slug, nil, :duplicate_route}
           ]
  end

  test "rejects removed modules and legacy returns in handler result positions", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      alias Nex.{Res, Datastar}
      def mount(_req), do: {:redirect, "/login"}
      def render(assigns), do: inspect(assigns)
      def save(req) do
        if req.query["id"], do: {:redirect, "/ok", 303}, else: :empty
      end
      def refresh(_req), do: {:refresh, "/"}
      def valid(_req), do: Nex.json(%{kind: :not_found})
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      def get(_req), do: Nex.Res.json(%{})
      def delete(_req) do
        case :not_found do
          :not_found -> :not_found
          _ -> Nex.Datastar
        end
      end
    end
    """)

    assert %{ok: false, issues: issues} = check(src)
    assert Enum.count(issues, &(&1.code == :legacy_api_usage)) == 4
    assert Enum.count(issues, &(&1.code == :legacy_return_value)) == 5
    assert Enum.all?(issues, &(&1.severity == :error))
  end

  test "mix nex.check --json reports routes and raises on errors", %{src: src} do
    previous = Application.fetch_env(:nex_core, :src_path)
    Application.put_env(:nex_core, :src_path, src)

    on_exit(fn ->
      case previous do
        {:ok, path} -> Application.put_env(:nex_core, :src_path, path)
        :error -> Application.delete_env(:nex_core, :src_path)
      end
    end)

    file =
      write(
        src,
        "pages/index.ex",
        "defmodule NexCore.Pages.Index do\n  def render(_), do: \"OK\"\nend"
      )

    output = capture_io(fn -> Mix.Tasks.Nex.Check.run(["--json"]) end)

    assert %{"ok" => true, "routes" => %{"pages" => [%{"module" => "NexCore.Pages.Index"}]}} =
             Jason.decode!(output)

    assert capture_io(fn -> Mix.Tasks.Nex.Routes.run(["--json"]) end) == output

    File.write!(file, "defmodule NexCore.Pages.Index do\nend")

    output =
      capture_io(fn ->
        assert_raise Mix.Error, "nex.check found 1 error(s)", fn ->
          Mix.Tasks.Nex.Check.run(["--json"])
        end
      end)

    assert %{"ok" => false, "issues" => [%{"code" => "missing_render"}]} = Jason.decode!(output)
  end

  test "rejects missing sources, wrong modules, invalid mounts and flat action parameters", %{
    src: src
  } do
    assert [%{code: :missing_source}] = check(Path.join(src, "missing")).issues

    write(src, "pages/index.ex", """
    defmodule Wrong.Pages.Other do
      def render(_assigns), do: "Wrong"
    end
    """)

    write(src, "pages/other.ex", """
    defmodule Demo.Pages.Other do
      def mount(), do: %{}
      def render(_assigns), do: "Page"
      def update(%{"id" => _}), do: Nex.empty()
    end
    """)

    assert %{ok: false, issues: issues} = check(src)

    assert Enum.sort(Enum.map(issues, & &1.code)) ==
             [
               :invalid_action_signature,
               :invalid_mount_signature,
               :invalid_route,
               :missing_render
             ]
  end

  test "rejects invalid catch-all positions, repeated parameters and overlapping patterns", %{
    src: src
  } do
    for {name, mod} <- [
          {"[...rest]/edit", "Rest.Edit"},
          {"[id]/[id]", "Id.Id"},
          {"docs/index", "Docs.Index"},
          {"docs/[[...slug]]", "Docs.Slug"},
          {"docs/[...path]", "Docs.Path"}
        ] do
      write(src, "pages/#{name}.ex", "defmodule Demo.Pages.#{mod} do\n def render(_), do: 1\nend")
    end

    assert %{ok: false, issues: issues} = check(src)
    assert Enum.count(issues, &(&1.code == :duplicate_route)) == 2
    assert Enum.count(issues, &(&1.code == :invalid_route)) == 2
  end

  test "shares action and method eligibility with the runtime", %{
    src: src
  } do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def render(_), do: "Page"
      def mount(_), do: %{}
      def layout(_), do: :none
      def head(_), do: []
      def create(_req), do: Nex.empty()
      defp helper(_), do: Nex.empty()
    end
    defmodule Demo.Shared do
      def mount(), do: :unrelated
      def other(_), do: :not_found
    end
    """)

    write(src, "api/items.ex", ~S'''
    defmodule Demo.Api.Items do
      def head(_), do: Nex.empty()
      def options(_), do: Nex.empty()
      def get(_), do: Nex.empty()
    end
    ''')

    assert %{routes: routes, issues: []} = check(src)
    assert [%{actions: ["create"]}] = routes.pages
    assert [%{methods: ["GET", "HEAD", "OPTIONS"]}] = routes.api
  end

  test "rejects page routes shadowed by framework dispatch", %{src: src} do
    for prefix <- ~w(api ws static) do
      write(src, "pages/#{prefix}/index.ex", """
      defmodule Demo.Pages.#{Macro.camelize(prefix)}.Index do
        def render(_assigns), do: "hidden"
      end
      """)
    end

    assert %{ok: false, issues: issues} = check(src)
    assert length(issues) == 3
    assert Enum.all?(issues, &(&1.message =~ "reserved"))
  end

  test "handlers reject incompatible patterns and do not expose public helpers", %{src: src} do
    write(src, "pages/index.ex", ~S'''
    defmodule Demo.Pages.Index do
      def mount(:bad), do: %{}
      def mount("bad"), do: %{}
      def render(_), do: "Page"
      def create(req), do: Nex.json(req.body)
      def typed(%Nex.Req{}), do: Nex.empty()
      def helper(value), do: value
      def save("bad"), do: Nex.empty()
      def remove(%URI{}), do: Nex.empty()
      def paths(_req), do: []
      def render_mode(_req), do: :static
    end
    ''')

    write(src, "api/hello.ex", """
    defmodule Demo.Api.Hello do
      def get(:bad), do: Nex.empty()
      def get("bad"), do: Nex.empty()
      def post(123), do: Nex.empty()
      def put([_]), do: Nex.empty()
      def patch(%Nex.Req{} = req), do: Nex.json(req.body)
    end
    """)

    assert %{ok: false, routes: routes, issues: issues} = check(src)
    assert [%{actions: ["create", "typed"]}] = routes.pages
    assert [%{methods: ["PATCH"]}] = routes.api

    assert Enum.frequencies_by(issues, & &1.code) == %{
             invalid_api_arity: 4,
             invalid_mount_signature: 2,
             invalid_action_signature: 1
           }
  end

  test "rejects unreachable callbacks and keeps typed helpers private", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def mount(req) when is_binary(req), do: %{}
      def render(:bad), do: ""
      def helper(%URI{}), do: :ok
      def create(req) when is_list(req), do: Nex.empty()
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      def get(%Nex.Req{method: "POST"}), do: Nex.empty()
      def post(req) when is_list(req), do: Nex.empty()
      alias URI, as: Req
      def put(%Req{}), do: Nex.empty()
      def patch(%Nex.Req{query: 1}), do: Nex.empty()
    end
    """)

    assert %{ok: false, issues: issues, routes: routes} = check(src)
    assert [%{actions: []}] = routes.pages
    assert [%{methods: []}] = routes.api

    assert Enum.map(issues, &{&1.line, &1.code}) == [
             {2, :invalid_api_arity},
             {3, :invalid_api_arity},
             {5, :invalid_api_arity},
             {6, :invalid_api_arity},
             {2, :invalid_mount_signature},
             {3, :invalid_render_signature},
             {5, :invalid_action_signature}
           ]
  end

  test "requires method coverage including HEAD fallback and all page action verbs", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def mount(%Nex.Req{method: "HEAD"}), do: %{}
      def render(assigns) when is_list(assigns), do: ""
      def submit(req) when req.method == "POST", do: Nex.empty()
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      def get(%Nex.Req{method: "GET"}), do: Nex.empty()
      def post(%Req{}), do: Nex.empty()
    end
    """)

    assert %{ok: false, issues: issues, routes: routes} = check(src)
    assert [%{methods: []}] = routes.api
    assert [%{actions: []}] = routes.pages

    assert Enum.map(issues, & &1.code) == [
             :invalid_api_arity,
             :invalid_api_arity,
             :invalid_mount_signature,
             :invalid_render_signature,
             :invalid_action_signature
           ]
  end

  test "combines compatible clauses and resolves request aliases in declaration order", %{
    src: src
  } do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      alias Nex.{Req, Response}
      def mount(%Req{method: "GET"}), do: %{}
      def mount(%Req{method: "HEAD"}), do: %{}
      def render(:bad), do: ""
      def render(%{} = assigns) when is_map(assigns), do: ""
      def save(%Req{method: "POST"} = request), do: Nex.json(request.body)
      def save(%Req{method: method}) when method in ["PUT","PATCH","DELETE"], do: Nex.empty()
      def helper(%URI{}), do: :ok
      def format(%URI{} = value), do: value
      def other(value), do: value
      defp secret(req), do: req
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      alias Nex.Req, as: Request
      def get(%Request{method: "GET"}), do: Nex.empty()
      def head(req) when is_struct(req, Request), do: Nex.empty()
      def post(:bad), do: :bad
      def post(%Request{}), do: Nex.empty()
    end
    """)

    assert %{ok: true, issues: [], routes: routes} = check(src)
    assert [%{methods: ["GET", "HEAD", "POST"]}] = routes.api
    assert [%{actions: ["save"]}] = routes.pages
  end

  test "warns about unregistered request-like arguments without exporting helpers", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def render(_), do: ""
      def save(request), do: Nex.empty()
      def other(context), do: Nex.json(context.body)
      def helper(value), do: value
    end
    """)

    assert %{ok: true, issues: issues, routes: %{pages: [%{actions: []}]}} = check(src)
    assert Enum.map(issues, & &1.line) == [3, 4]

    assert Enum.all?(
             issues,
             &(&1.severity == :warning and &1.code == :unregistered_action and
                 &1.message =~ "%Nex.Req{}")
           )
  end

  test "rejects disjoint guard operands and distinguishes strict numeric equality", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def mount(req) when req == :bad, do: %{}
      def render(assigns) when [] === assigns, do: ""
      def submit(req) when req.query == 4, do: Nex.empty()
      def remove(req) when req.method in [:delete, :put], do: Nex.empty()
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      def get(req) when req.method == :get, do: Nex.empty()
      def post(req) when 1 === 1.0, do: Nex.empty()
      def patch(req) when 1 == 1.0, do: Nex.empty()
      def put(req) when 1 !== 1.0, do: Nex.empty()
      def delete(req) when 1 != 1.0, do: Nex.empty()
    end
    """)

    assert %{ok: false, issues: issues, routes: routes} = check(src)
    assert [%{methods: ["PATCH", "PUT"]}] = routes.api
    assert [%{actions: []}] = routes.pages

    assert Enum.map(issues, &{&1.line, &1.code}) == [
             {2, :invalid_api_arity},
             {3, :invalid_api_arity},
             {6, :invalid_api_arity},
             {2, :invalid_mount_signature},
             {3, :invalid_render_signature},
             {4, :invalid_action_signature},
             {5, :invalid_action_signature}
           ]
  end

  test "warns only when an unknown guard is needed to cover a method", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def mount(req) when custom_guard(req), do: %{}
      def mount(%Nex.Req{method: "GET"}), do: %{}
      def render(assigns) when map_size(assigns) > 1, do: ""
      def render(_), do: ""
      def save(req) when custom_guard(req), do: Nex.empty()
      def remove(req) when custom_guard(req), do: Nex.empty()
      def remove(_req), do: Nex.empty()
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      def get(req) when custom_guard(req), do: Nex.empty()
      def post(req) when custom_guard(req), do: Nex.empty()
      def post(req), do: Nex.empty()
    end
    """)

    assert %{ok: true, issues: issues, routes: routes} = check(src)
    assert [%{methods: ["GET", "POST"]}] = routes.api
    assert [%{actions: ["remove", "save"]}] = routes.pages
    assert Enum.map(issues, & &1.line) == [2, 2, 6]
    assert Enum.all?(issues, &(&1.severity == :warning and &1.code == :unverified_guard))
    output = capture_io(fn -> Mix.Tasks.Nex.Routes.print(check(src), false) end)
    assert output =~ "[warning] [unverified_guard] Cannot verify the guard on get/1"
    assert output =~ "fallback clause"
  end

  test "partial request patterns require a fallback for complete coverage", %{src: src} do
    write(src, "pages/index.ex", ~S'''
    defmodule Demo.Pages.Index do
      def render(_), do: "Page"
      def save(%Nex.Req{body: %{"name" => _}}), do: Nex.text("accepted")
      def edit(%Nex.Req{query: %{"item" => %{"name" => _}}}), do: Nex.empty()
      def export(%Nex.Req{path: "/only"}), do: Nex.empty()
      def upload(%Nex.Req{path: <<"/files/", _::binary>>}), do: Nex.empty()
      def same(%Nex.Req{query: x, cookies: x}), do: Nex.empty()
      def signed(%Nex.Req{headers: %{"x-id" => _}}), do: Nex.empty()
      def plain(%Nex.Req{body: _, query: %{}, headers: _, cookies: _, path: _}), do: Nex.empty()
      def fallback(%Nex.Req{body: %{"name" => _}}), do: Nex.empty()
      def fallback(_), do: Nex.empty()
    end
    ''')

    write(src, "api/items.ex", ~S'''
    defmodule Demo.Api.Items do
      def post(%Nex.Req{body: %{}}), do: Nex.empty()
      def put(%Nex.Req{query: %{"id" => _}}), do: Nex.empty()
      def put(_), do: Nex.empty()
    end
    ''')

    assert %{ok: true, issues: issues, routes: routes} = check(src)
    assert [%{actions: actions}] = routes.pages
    assert "save" in actions
    assert [%{methods: ["POST", "PUT"]}] = routes.api
    assert Enum.map(issues, & &1.line) == [2, 3, 4, 5, 6, 7, 8]
    assert Enum.all?(issues, &(&1.code == :unverified_guard and &1.severity == :warning))

    assert Enum.any?(
             issues,
             &(&1.message =~ "save/1" and &1.message =~ "pattern" and
                 &1.message =~ "fallback clause")
           )
  end

  test "short circuit guards distinguish failure from false", %{src: src} do
    write(src, "api/items.ex", ~S'''
    defmodule Demo.Api.Items do
      def post(req) when req.missing != nil, do: Nex.empty()
      def put(req) when not (req.missing == 1), do: Nex.empty()
      def patch(req) when req.missing == 1 or true, do: Nex.empty()
      def delete(req) when true or req.missing == 1, do: Nex.empty()
      def head(req) when req.body.foo == 1 or true, do: Nex.empty()
      def get(req) when req.missing == 1 when true, do: Nex.empty()
    end
    ''')

    assert %{ok: false, issues: issues, routes: routes} = check(src)
    assert [%{methods: ["DELETE", "GET", "HEAD"]}] = routes.api

    assert Enum.map(issues, &{&1.line, &1.code}) ==
             [
               {2, :invalid_api_arity},
               {3, :invalid_api_arity},
               {4, :invalid_api_arity},
               {6, :unverified_guard}
             ]
  end

  test "accepts request map patterns and the struct tag without exposing helpers", %{src: src} do
    write(src, "pages/index.ex", """
    defmodule Demo.Pages.Index do
      def render(_), do: "Page"
      def mount(%{}), do: %{}
      def save(req) when req.__struct__ == Nex.Req, do: Nex.empty()
      def helper(value), do: value
    end
    """)

    write(src, "api/items.ex", """
    defmodule Demo.Api.Items do
      def get(%{method: "GET"}), do: Nex.empty()
      def get(%{method: "HEAD"}), do: Nex.empty()
      def post(%{body: _, query: %{}}), do: Nex.empty()
    end
    """)

    assert %{ok: true, issues: [], routes: routes} = check(src)
    assert [%{methods: ["GET", "POST"]}] = routes.api
    assert [%{actions: ["save"]}] = routes.pages
  end

  defp check(src),
    do: Nex.Check.run(src_path: src, app_module: Demo)

  defp write(src, relative, code) do
    path = Path.join(src, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, code)
    path
  end
end
