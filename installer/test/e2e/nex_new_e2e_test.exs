defmodule Mix.Tasks.Nex.NewE2ETest do
  @moduledoc """
  End-to-end tests for the Nex project generator.

  These tests generate real projects, compile them, start dev servers and OTP releases,
  and make HTTP requests to verify everything works.

  Run with: mix test --include e2e_server
  """
  use ExUnit.Case, async: false
  import ExUnit.CaptureIO

  @moduletag timeout: 180_000

  for starter <- ["basic", "saas"] do
    @tag :e2e_server
    @tag timeout: 360_000
    test "#{starter} serves HTTP from a standalone release" do
      starter = unquote(starter)
      name = "release_#{starter}"
      project = generate(name, ["--starter", starter])
      on_exit(fn -> cleanup(project) end)
      File.mkdir_p!(Path.join(project, "priv/static"))
      File.write!(Path.join(project, "priv/static/probe.txt"), "release asset")

      if starter == "basic" do
        File.write!(Path.join(project, "src/pages/probe.ex"), """
        defmodule ReleaseBasic.Pages.Probe do
          use Nex
          def render_mode, do: :static
          def mount(_req), do: %{title: "Probe", marker: System.fetch_env!("NEX_BUILD_MARKER")}
          def render(assigns), do: ~H"<p>{@marker}</p>"
        end
        """)
      end

      for args <- [["deps.get", "--only", "prod"], ["nex.build"], ["release"]] do
        {output, status} =
          System.cmd("mix", args,
            cd: project,
            stderr_to_stdout: true,
            env: [{"MIX_ENV", "prod"}, {"NEX_BUILD_MARKER", "compiled at build time"}]
          )

        assert status == 0, output
      end

      release = Path.join(Path.dirname(project), "runtime")
      File.rename!(Path.join(project, "_build/prod/rel/#{name}"), release)
      File.rm_rf!(project)
      refute File.exists?(Path.join(release, "src"))
      assert Path.wildcard(Path.join(release, "lib/mix-*")) == []

      server =
        Port.open({:spawn_executable, Path.join(release, "bin/#{name}")}, [
          :binary,
          :exit_status,
          :stderr_to_stdout,
          args: ["start"],
          cd: String.to_charlist(release),
          env: [
            {~c"PATH", ~c"/usr/bin:/bin"},
            {~c"HOST", ~c"127.0.0.1"},
            {~c"PORT", ~c"0"},
            {~c"SECRET_KEY_BASE", to_charlist(Base.encode64(:crypto.strong_rand_bytes(48)))},
            {~c"DATABASE_URL", false},
            {~c"NEX_BUILD_MARKER", false},
            {~c"MIX_ENV", false}
          ]
        ])

      try do
        port = await_listener(server, "")
        assert {200, body} = http_get(port, "/")
        assert body =~ "<!DOCTYPE html>"
        refute body =~ "htmx.org"
        assert body =~ "<main"
        assert body =~ Macro.camelize(name)
        assert body =~ "/static/nex.css"
        refute body =~ "cdn."
        assert {200, css} = http_get(port, "/static/nex.css")
        assert css =~ "Geist Sans"
        assert {200, "wOF2" <> _} = http_get(port, "/static/fonts/Geist-Variable.woff2")
        assert {200, "release asset"} = http_get(port, "/static/probe.txt")

        if starter == "basic" do
          assert body =~ "/nex/live.js"
          assert body =~ "data-phx-session"
          assert {200, probe} = http_get(port, "/probe")
          assert probe =~ "compiled at build time"
          assert {200, %{"message" => "Hello, World!"}} = http_get(port, "/api/hello")
        else
          assert {200, %{"database" => "ready", "service" => ^name}} =
                   http_get(port, "/api/health")

          assert {302, _} = http_get(port, "/dashboard")
          assert {200, _} = http_get(port, "/login")
        end
      after
        stop_server(server)
      end
    end
  end

  # =========================================================================
  # basic (LiveView)
  # =========================================================================

  describe "basic starter (LiveView)" do
    setup do
      project = generate("e2e_basic")
      on_exit(fn -> cleanup(project) end)
      {:ok, project: project}
    end

    test "generates correct file set with no stale layouts.ex", %{project: p} do
      assert_files_exist(p, [
        "mix.exs",
        "src/application.ex",
        "src/pages/_app.ex",
        "src/pages/_document.ex",
        "src/pages/index.ex",
        "src/api/hello.ex",
        "src/components/card.ex",
        ".gitignore",
        "Dockerfile",
        "AGENTS.md",
        ".agents/skills/nex-project/SKILL.md",
        ".agents/skills/nex-project/agents/openai.yaml",
        "README.md"
      ])

      refute File.exists?(Path.join(p, "src/layouts.ex")),
             "src/layouts.ex should not exist (replaced by _app.ex + _document.ex)"

      app = File.read!(Path.join(p, "src/pages/_app.ex"))
      assert app =~ "Pages.App"

      doc = File.read!(Path.join(p, "src/pages/_document.ex"))
      assert doc =~ "Pages.Document"
      refute doc =~ "htmx.org"
    end

    test "compiles without errors", %{project: p} do
      assert {_, 0} = run(p, "mix", ["deps.get"])
      assert {_, 0} = run(p, "mix", ["compile"])
      assert {_, 0} = run(p, "mix", ["nex.check"])
    end

    # Server test — run with: mix test --include e2e_server
    @tag :e2e_server
    test "starts and serves pages and API", %{project: p} do
      with_server(p, fn port ->
        {status, body} = http_get(port, "/")
        assert status == 200
        assert body =~ "<!DOCTYPE html>"
        assert body =~ "/nex/live.js"
        assert body =~ "csrf-token"

        {status, body} = http_get(port, "/api/hello")
        assert status == 200
        assert %{"message" => "Hello, World!", "timestamp" => timestamp} = body
        assert {:ok, _, 0} = DateTime.from_iso8601(timestamp)
      end)
    end
  end

  # =========================================================================
  # saas
  # =========================================================================

  describe "saas starter" do
    setup do
      project = generate("e2e_saas", ["--starter", "saas"])
      on_exit(fn -> cleanup(project) end)
      {:ok, project: project}
    end

    test "generates auth, database, and page files", %{project: p} do
      expected = ~w(
        src/accounts.ex src/data.ex src/workspace.ex
        src/plugs/require_auth.ex src/components/flash.ex
        src/pages/_app.ex src/pages/_document.ex
        src/pages/index.ex src/pages/login.ex
        src/pages/signup.ex src/pages/dashboard.ex
        src/api/health.ex db/.gitkeep
      )

      for file <- expected do
        assert File.exists?(Path.join(p, file)), "missing: #{file}"
      end

      assert File.exists?(Path.join(p, ".agents/skills/nex-project/SKILL.md"))
      assert File.exists?(Path.join(p, ".agents/skills/nex-project/agents/openai.yaml"))
      refute File.exists?(Path.join(p, "src/layouts.ex"))

      # Verify auth-aware layout
      app = File.read!(Path.join(p, "src/pages/_app.ex"))
      assert app =~ "@current_user"
    end

    test "compiles without errors", %{project: p} do
      assert {_, 0} = run(p, "mix", ["deps.get"])
      assert {_, 0} = run(p, "mix", ["compile"])
      assert {_, 0} = run(p, "mix", ["nex.check"])
    end

    @tag :e2e_server
    test "starts and serves pages and health endpoint", %{project: p} do
      with_server(p, fn port ->
        # Homepage loads
        {status, body} = http_get(port, "/")
        assert status == 200
        assert body =~ "<!DOCTYPE html>"

        # Health API responds
        {status, body} = http_get(port, "/api/health")
        assert status == 200
        assert %{"ok" => true, "service" => "e2e_saas", "database" => "ready"} = body

        base = "http://127.0.0.1:#{port}"
        assert {401, %{"error" => _}} = http_get(port, "/api/projects")
        assert {302, _} = http_get(port, "/settings")
        credentials = %{email: "test@example.com", password: "password123"}

        favicon = Req.get!(base <> "/favicon.ico", redirect: false)
        assert favicon.status == 404

        favicon_cookies =
          Req.Response.get_header(favicon, "set-cookie")
          |> Enum.map_join("; ", &hd(String.split(&1, ";")))

        assert %Req.Response{status: 200, body: signup} =
                 Req.get!(base <> "/signup", headers: [{"cookie", favicon_cookies}])

        refute signup =~ "Please sign in to continue."
        assert Req.get!(base <> "/favicon.ico/private", redirect: false).status == 302

        assert %Req.Response{status: 403} =
                 Req.post!(base <> "/api/signup", form: credentials, redirect: false)

        signed_in = submit(base, signup, "signup", Map.put(credentials, :name, "Alex"), [])

        cookies =
          Req.Response.get_header(signed_in, "set-cookie")
          |> Enum.map_join("; ", &hd(String.split(&1, ";")))

        headers = [{"cookie", cookies}]
        dashboard = Req.get!(base <> "/dashboard", headers: headers, redirect: false)
        assert dashboard.status == 200
        assert dashboard.body =~ "Alex"
        [_, id] = Regex.run(~r/name="project_id" value="([0-9]+)"/, dashboard.body)

        assert %{"projects" => [%{"id" => project_id}]} =
                 Req.get!(base <> "/api/projects", headers: headers).body

        assert to_string(project_id) == id
        task = %{project_id: id, title: "Review launch copy"}
        submit(base, dashboard.body, "create_task", task, headers)
        board = Req.get!(base <> "/dashboard", headers: headers).body
        assert board =~ task.title
        [_, task_id] = Regex.run(~r/name="task_id" value="([0-9]+)"/, board)
        submit(base, board, "complete_task", %{project_id: id, task_id: task_id}, headers)
        assert Req.get!(base <> "/dashboard", headers: headers).body =~ "1/1 complete"

        settings = Req.get!(base <> "/settings", headers: headers).body
        submit(base, settings, "update_profile", %{name: "Jamie"}, headers)
        assert Req.get!(base <> "/dashboard", headers: headers).body =~ "Jamie"

        submit(base, dashboard.body, "archive_project", %{project_id: id}, headers)
        assert Req.get!(base <> "/dashboard", headers: headers).body =~ "No projects yet"

        submit(
          base,
          dashboard.body,
          "create_project",
          %{name: "Starter test", plan: "growth"},
          headers
        )

        projects = Req.get!(base <> "/dashboard", headers: headers).body
        assert projects =~ "Starter test"
        assert projects =~ "Growth"

        assert %{"projects" => [%{"name" => "Starter test", "plan" => "growth"}]} =
                 Req.get!(base <> "/api/projects", headers: headers).body

        submit(base, dashboard.body, "logout", %{}, headers)
        assert Req.get!(base <> "/dashboard", headers: headers, redirect: false).status == 302
        assert {200, login} = http_get(port, "/login")
        response = submit(base, login, "login", credentials, [])
        assert Req.Response.get_header(response, "location") == ["/dashboard"]
      end)
    end
  end

  # =========================================================================
  # AI onboarding content verification
  # =========================================================================

  describe "AI onboarding files" do
    setup do
      project = generate("e2e_agents")
      on_exit(fn -> cleanup(project) end)
      {:ok, project: project}
    end

    test "keeps AGENTS.md lightweight and moves canonical rules into the project skill", %{
      project: p
    } do
      agents = File.read!(Path.join(p, "AGENTS.md"))
      skill = File.read!(Path.join(p, ".agents/skills/nex-project/SKILL.md"))
      openai_yaml = File.read!(Path.join(p, ".agents/skills/nex-project/agents/openai.yaml"))

      assert agents =~ ".agents/skills/nex-project/SKILL.md"
      assert agents =~ "nex-project"
      refute agents =~ "Critical Anti-Patterns"
      refute agents =~ "single source of truth"

      # Layout system
      assert skill =~ "_app.ex"
      assert skill =~ "_document.ex"
      refute skill =~ "layouts.ex"

      # Routing
      assert skill =~ "[[...path]]"
      assert skill =~ "[id]"

      # Request and response contract
      assert skill =~ "def mount(_req)"
      assert skill =~ "Nex.status(404)"
      assert skill =~ "Nex.empty()"
      assert skill =~ "Nex.Response"
      assert skill =~ "Nex.json"
      assert skill =~ "Nex.Config.configure/1"

      # LiveView helpers
      assert skill =~ "Nex.Page"
      assert skill =~ "phx-click"

      # Convention error pages
      assert skill =~ "Error404"

      # Per-page layout
      assert skill =~ "layout, do: :none"

      # req/body contract
      assert skill =~ "Nex.Req"
      assert skill =~ "req.body"
      assert skill =~ "when no body is present"

      assert openai_yaml =~ "display_name: \"Nex Project\""
      assert openai_yaml =~ "nex-project skill"
    end
  end

  # =========================================================================
  # Helpers
  # =========================================================================

  defp generate(name, extra_args \\ []) do
    tmp =
      Path.join(
        System.tmp_dir!(),
        "nex_e2e_#{System.pid()}_#{System.unique_integer([:positive])}"
      )

    File.rm_rf!(tmp)
    File.mkdir_p!(tmp)

    original_skip = System.get_env("NEX_NEW_SKIP_DEPS")
    System.put_env("NEX_NEW_SKIP_DEPS", "1")
    Mix.Task.reenable("nex.new")

    capture_io(fn ->
      Mix.Tasks.Nex.New.run([name, "--path", tmp | extra_args])
    end)

    restore_env("NEX_NEW_SKIP_DEPS", original_skip)

    project = Path.join(tmp, name)

    # Override hex dependency with local path for testing
    framework_path = Path.expand("../../../framework", __DIR__)
    patch_deps_to_local_path(project, framework_path)

    project
  end

  defp patch_deps_to_local_path(project, framework_path) do
    mix_path = Path.join(project, "mix.exs")
    content = File.read!(mix_path)

    patched =
      content
      |> String.replace(
        ~r/\{:nex_core, "~> [^"]+"\}/,
        "{:nex_core, path: \"#{framework_path}\"}"
      )
      |> String.replace(
        ~r/\{:nex_base, "~> [^"]+"\}/,
        "{:nex_base, path: \"#{Path.expand("../../../nex_base", __DIR__)}\"}"
      )

    File.write!(mix_path, patched)
  end

  defp run(project, cmd, args) do
    {output, code} =
      System.cmd(cmd, args,
        cd: project,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "dev"}]
      )

    {output, code}
  end

  defp with_server(project, test) do
    assert {_, 0} = run(project, "mix", ["deps.get"])
    assert {_, 0} = run(project, "mix", ["compile"])

    server =
      Port.open({:spawn_executable, System.find_executable("mix")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["nex.dev", "--host", "127.0.0.1", "--port", "0"],
        cd: String.to_charlist(project),
        env: [{~c"MIX_ENV", ~c"dev"}]
      ])

    try do
      test.(await_listener(server, ""))
    after
      stop_server(server)
    end
  end

  defp await_listener(server, log) do
    receive do
      {^server, {:data, data}} ->
        log = log <> data

        case Regex.run(~r/(?:URL: http:\/\/| at )127\.0\.0\.1:(\d+)\s/, log) do
          [_, port] -> String.to_integer(port)
          nil -> await_listener(server, log)
        end

      {^server, {:exit_status, status}} ->
        flunk("Server exited with status #{status}:\n#{log}")
    after
      30_000 -> flunk("Timed out waiting for listener:\n#{log}")
    end
  end

  defp stop_server(server) do
    with {:os_pid, pid} <- Port.info(server, :os_pid) do
      System.cmd("kill", ["-TERM", Integer.to_string(pid)], stderr_to_stdout: true)

      receive do
        {^server, {:exit_status, _}} -> :ok
      after
        5_000 ->
          if Port.info(server, :os_pid) == {:os_pid, pid} do
            System.cmd("kill", ["-KILL", Integer.to_string(pid)], stderr_to_stdout: true)
            assert_receive {^server, {:exit_status, _}}, 5_000
          end
      end
    end
  end

  defp submit(base, html, action, params, headers) do
    path = "/api/" <> action
    [_, form] = Regex.run(~r/<form[^>]*action="#{Regex.escape(path)}"[^>]*>(.*?)<\/form>/s, html)
    [_, csrf] = Regex.run(~r/name="_csrf_token" value="([^"]+)"/, form)

    response =
      Req.post!(base <> path,
        form: Map.put(params, :_csrf_token, csrf),
        headers: headers,
        redirect: false
      )

    assert response.status == 302
    response
  end

  defp http_get(port, path) do
    {:ok, _} = Application.ensure_all_started(:req)
    url = "http://127.0.0.1:#{port}#{path}"

    case Req.get(url, receive_timeout: 10_000, retry: false, redirect: false) do
      {:ok, %{status: status, body: body}} ->
        {status, body}

      {:error, reason} ->
        raise "HTTP GET #{url} failed: #{inspect(reason)}"
    end
  end

  defp assert_files_exist(project, files) do
    for file <- files do
      assert File.exists?(Path.join(project, file)), "expected file missing: #{file}"
    end
  end

  defp cleanup(project) do
    parent = Path.dirname(project)
    File.rm_rf!(parent)
  end

  defp restore_env(key, nil), do: System.delete_env(key)
  defp restore_env(key, value), do: System.put_env(key, value)
end
