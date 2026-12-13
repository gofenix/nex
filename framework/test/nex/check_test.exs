defmodule Nex.CheckTest do
  use ExUnit.Case, async: false
  import ExUnit.CaptureIO

  setup do
    src = Path.join(System.tmp_dir!(), "nex-check-#{System.unique_integer([:positive])}")
    File.mkdir_p!(src)
    on_exit(fn -> File.rm_rf!(src) end)
    %{src: src}
  end

  test "reports routes and checks static and interpolated HTMX targets", %{src: src} do
    write(src, "priv/static/demo.css", "body {}")

    index =
      write(src, "pages/index.ex", ~S'''
      defmodule Demo.Pages.Index do
        def mount(%Nex.Req{} = _req), do: %{status: :empty}
        def render(assigns) do
          ~H"""
          <a hx-get="/users/42?view=card#top">Page</a>
          <a hx-get={"/api/users/42"}>API</a>
          <a hx-get="/static/demo.css">Asset</a>
          <a hx-get="https://example.test">External</a>
          <a hx-get="">Empty</a>
          <a hx-get="#top">Anchor</a>
          <button hx-post="/save">Save</button>
          <button hx-post={@url}>Dynamic</button>
          <button hx-post={"/absent" <> @url}>Expression</button>
          """
        end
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

    write(src, "components/valid.ex", ~S'''
    defmodule Demo.Components.Valid do
      def card(assigns) do
        ~H"""
        <button hx-post="/users/#{@id}/save?q=1#top">Save</button>
        <button hx-post={"/users/#{Map.get(@user, "id")}/save"}>Save</button>
        <button hx-patch="/api/users/42">Patch</button>
        """
      end
    end
    ''')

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

    file =
      write(src, "components/broken.ex", ~S'''
      defmodule Demo.Components.Broken do
        def card(assigns) do
          ~H"""
          <button hx-post="/users/42/missing?view=card">Broken action</button>
          <button hx-delete={"/api/users/42"}>Broken method</button>
          <button hx-put="/api/absent">Broken route</button>
          <a hx-get="/absent">Broken page</a>
          <button hx-post={"/users/#{Map.get(@user, "id")}/absent#top"}>Broken interpolation</button>
          """
        end
      end
      ''')

    assert %{ok: false, issues: issues} = check(src)

    assert Enum.map(issues, &{&1.code, &1.file, &1.line}) ==
             for(line <- 4..8, do: {:broken_hx_target, file, line})

    assert Enum.at(issues, 0).message =~ "/users/42/missing?view=card"
    assert Enum.at(issues, 1).message =~ "DELETE support"
  end

  test "uses route precedence when checking the target HTTP method", %{src: src} do
    write(src, "api/[id].ex", "defmodule Demo.Api.Id do\n  def get(_req), do: Nex.empty()\nend")

    write(
      src,
      "api/fixed.ex",
      "defmodule Demo.Api.Fixed do\n  def post(_req), do: Nex.empty()\nend"
    )

    file =
      write(src, "pages/index.ex", ~S'''
      defmodule Demo.Pages.Index do
        def render(_assigns), do: ~S(<a hx-get="/api/fixed">Wrong method</a><a hx-get="/api/42">OK</a>)
      end
      ''')

    assert [%{file: ^file, line: 2, code: :broken_hx_target}] = check(src).issues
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

  test "shares action and method eligibility with the runtime and checks API templates", %{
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
      def get(_), do: ~S(<button hx-post="/mount"></button>)
    end
    ''')

    assert %{routes: routes, issues: [%{code: :broken_hx_target}]} = check(src)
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
      def render(_), do: ~S(<a hx-get="/static/absent.zzz">Absent</a>)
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
             invalid_action_signature: 1,
             broken_hx_target: 1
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

  defp check(src),
    do: Nex.Check.run(src_path: src, app_module: Demo, priv_dir: Path.join(src, "priv"))

  defp write(src, relative, code) do
    path = Path.join(src, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, code)
    path
  end
end
