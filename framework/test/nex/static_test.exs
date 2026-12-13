defmodule Nex.StaticTest do
  use ExUnit.Case, async: false
  use Nex.Test
  import Plug.Conn, only: [get_resp_header: 2]

  defmodule Pages.Index do
    def render_mode, do: :static

    def mount(req) do
      %{
        data:
          inspect(
            {req.query, req.headers, req.cookies, Nex.Session.get(:user), Nex.Cookie.get("user")}
          )
      }
    end

    def render(assigns) do
      {:safe,
       ~s(<form method="post"><span>#{assigns.data}</span>#{elem(Nex.CSRF.csrf_input_tag(), 1)}</form>)}
    end
  end

  defmodule Pages.Blog.Id do
    def render_mode, do: {:revalidate, 1}
    def paths, do: [%{"id" => "a b"}]

    def mount(req) do
      action = Agent.get(Nex.StaticTest.Content, & &1)

      value =
        case action do
          {:wait, pid} ->
            send(pid, {:render, self()})

            receive do
              :continue -> "second"
            end

          :error ->
            raise "fixture unavailable"

          initial ->
            initial
        end

      %{data: "#{req.path}:#{req.query["id"]}:#{value}"}
    end

    def render(assigns), do: assigns.data
  end

  defmodule Pages.Docs.Path do
    def render_mode, do: :static
    def paths, do: [%{"path" => []}, %{"path" => ["a", "b"]}]
    def render(_assigns), do: "docs"
  end

  defmodule Pages.Bad do
    def render_mode, do: :static
    def render(_), do: Nex.Store.put(:x, "private")
  end

  defmodule Pages.Invalid.Id do
    def render_mode, do: :static
    def paths, do: [%{"id" => 1}]
  end

  @app "Nex.StaticTest"
  @compiled Nex.Static.Generated.Nex.StaticTest
  @moduletag :tmp_dir

  setup %{tmp_dir: src} do
    keys = [:src_path, :app_module, :env, :plugs]
    original = Keyword.take(Application.get_all_env(:nex_core), keys)
    Nex.Config.configure(src_path: src, app_module: @app, env: :prod, plugs: [])

    start_supervised!({Agent, fn -> "first" end}, id: :content)
    |> then(&Process.register(&1, Nex.StaticTest.Content))

    on_exit(fn ->
      Nex.Static.clean!(@app)
      name = Nex.RouteManifest.module_name(@app)
      :code.purge(name)
      :code.delete(name)
      for key <- keys, do: Application.delete_env(:nex_core, key)
      Nex.Config.configure(original)
      Nex.RouteDiscovery.clear_cache()
    end)

    :ok
  end

  defp build(files) do
    src = Nex.Config.src_path()

    for file <- files do
      path = Path.join([src, "pages", file])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "")
    end

    routes =
      for route <- Nex.Check.inventory(src, @app, :pages),
          do: Map.put(route, :module, Module.concat([route.entry.module]))

    body =
      quote do
        def routes(:pages), do: unquote(Macro.escape(routes))
        def routes(:api), do: []
      end

    Module.create(Nex.RouteManifest.module_name(@app), body, file: "fixture", line: 1)
    Nex.Static.build!(@app)
  end

  test "prebuilt HTML is anonymous, survives source removal and gets fresh request fields" do
    Nex.Session.put(:user, "private")
    assert build(["index.ex", "docs/[[...path]].ex"]) == 3

    File.rename!(
      Path.join(Nex.Config.src_path(), "pages"),
      Path.join(Nex.Config.src_path(), "hidden")
    )

    :code.purge(@compiled)
    :code.delete(@compiled)
    assert Code.ensure_loaded?(@compiled)
    assert_status(get("/docs"), 200)
    assert_status(get("/docs/a/b"), 200)
    assert_status(get("/docs/missing"), 404)
    assert_status(get("/", headers: [{"x-nex-prefetch", "true"}]), 204)

    first =
      get("/?input=private", cookies: %{"user" => "private"}, headers: [{"x-test", "private"}])

    second = get("/")
    assert get_resp_header(first, "cache-control") == ["private, no-store"]
    refute first.resp_body =~ "private"

    for key <- ["_nex_page_id", "_csrf_token"] do
      [_, value] = Regex.run(~r/name="#{key}" value="([^"]+)"/, first.resp_body)
      assert first.resp_body =~ ~s(= "#{value}")
      refute second.resp_body =~ value
    end
  end

  test "warm slots fill arbitrary request values without leaving build markers" do
    assert build(["index.ex"]) == 1
    {_, _, html, page, token} = apply(@compiled, :lookup, [{Pages.Index, %{}}])
    key = {Pages.Index, %{}, page}
    assert_status(get("/"), 200)
    assert :ets.lookup(:nex_static_cache, key) == []

    for _ <- 1..2 do
      conn = get("/", headers: [{"x-nex-prefetch", "true"}])
      assert_status(conn, 204)
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert [{^key, {_, _, {^html, slots}, ^page, ^token}}] = :ets.lookup(:nex_static_cache, key)
      assert length(slots) >= 4
    end

    assert {:ok, parts} = Nex.Static.fetch(Pages.Index, %{}, :static, "p", "token")
    assert is_list(parts)

    assert IO.iodata_to_binary(parts) ==
             html |> String.replace(page, "p") |> String.replace(token, "token")
  end

  test "hover refreshes an expired ISR entry and clicks recheck freshness" do
    assert build(["blog/[id].ex"]) == 1
    path = "/blog/a%20b"
    warm = fn -> assert_status(get(path, headers: [{"x-nex-prefetch", "true"}]), 204) end

    assert_html(get(path), "a b:first")

    for value <- ["second", "third"] do
      expire()
      Agent.update(Nex.StaticTest.Content, fn _ -> value end)
      warm.()
      Agent.update(Nex.StaticTest.Content, fn _ -> "after hover" end)
      assert_html(get(path), "a b:" <> value)
    end

    expire()
    assert_html(get(path), "a b:after hover")
  end

  test "stale readers share one refresh and regeneration errors retain the latest good HTML" do
    assert build(["blog/[id].ex"]) == 1
    path = "/blog/a%20b"
    assert_html(get(path), "/blog/a%20b:a b:first")
    assert_status(get("/blog/other"), 404)
    parent = self()
    Agent.update(Nex.StaticTest.Content, fn _ -> {:wait, parent} end)
    expire()
    request = Task.async(fn -> get(path) end)
    assert_receive {:render, worker}, 1500
    assert_html(get(path), "a b:first")
    send(worker, :continue)
    assert_html(Task.await(request), "a b:second")
    Agent.update(Nex.StaticTest.Content, fn _ -> :error end)
    assert_html(get(path), "a b:second")
    expire()

    assert ExUnit.CaptureLog.capture_log(fn -> assert_html(get(path), "a b:second") end) =~
             "fixture unavailable"
  end

  defp expire do
    params = %{"id" => "a b"}
    {_, _, _, id, _} = built = apply(@compiled, :lookup, [{Pages.Blog.Id, params}])
    key = {Pages.Blog.Id, params, id}

    [{_, latest}] =
      case :ets.lookup(:nex_static_cache, key) do
        [] -> [{key, built}]
        rows -> rows
      end

    :ets.insert(:nex_static_cache, {key, put_elem(latest, 0, 0)})
  end

  test "rejects invalid path values" do
    assert_raise ArgumentError, ~r/Invalid dynamic path/, fn -> build(["invalid/[id].ex"]) end
  end

  test "rejects writes to page state" do
    assert_raise RuntimeError, ~r/cannot write request state/, fn -> build(["bad.ex"]) end
  end

  test "mix nex.build packages static HTML for a fresh VM without sources", %{tmp_dir: src} do
    File.write!(Path.join(src, "mix.exs"), """
    defmodule PublicSite.MixProject do
      use Mix.Project
      def project, do: [app: :public_site, version: "0.1.0", prune_code_paths: false, elixirc_paths: ["src"]]
    end
    """)

    File.mkdir_p!(Path.join(src, "src/pages"))

    File.write!(Path.join(src, "src/pages/[slug].ex"), """
    defmodule PublicSite.Pages.Slug do
      def render_mode, do: :static
      def paths, do: [%{"slug" => "welcome"}]
      def mount(req), do: %{slug: req.query["slug"]}
      def render(assigns), do: System.fetch_env!("BUILD_TEXT") <> assigns.slug
    end
    """)

    paths = Path.wildcard(Path.join(Mix.Project.build_path(), "lib/*/ebin"))
    flags = "+S 2:2 " <> Enum.map_join(paths, " ", &~s(-pa "#{&1}"))
    env = [{"ERL_FLAGS", flags}, {"MIX_ENV", "prod"}]

    {output, status} =
      System.cmd("mix", ["nex.build"],
        cd: src,
        stderr_to_stdout: true,
        env: [{"BUILD_TEXT", "hello "} | env]
      )

    assert status == 0, output
    ebin = "_build/prod/lib/public_site/ebin"

    assert {:ok, [{:application, :public_site, props}]} =
             :file.consult(Path.join([src, ebin, "public_site.app"]))

    assert Nex.Static.Generated.PublicSite in props[:modules]
    File.rename!(Path.join(src, "src"), Path.join(src, "hidden"))

    script = ~S"""
    {:ok, _} = Application.ensure_all_started(:plug)
    Nex.Config.configure(app_module: PublicSite, env: :prod)
    Nex.Test.ensure_runtime()
    %{status: 200, resp_body: body} = Nex.Test.get("/welcome")
    true = body =~ "hello welcome"
    %{status: 404} = Nex.Test.get("/missing")
    """

    {output, status} =
      System.cmd("elixir", ["-pa", ebin, "-e", script],
        cd: src,
        stderr_to_stdout: true,
        env: [{"BUILD_TEXT", nil} | env]
      )

    assert status == 0, output
  end
end
