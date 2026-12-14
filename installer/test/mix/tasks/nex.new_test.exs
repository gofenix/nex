defmodule Mix.Tasks.Nex.NewTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  setup do
    original_skip = System.get_env("NEX_NEW_SKIP_DEPS")
    System.put_env("NEX_NEW_SKIP_DEPS", "1")
    Mix.Task.reenable("nex.new")

    tmp_dir = Path.join(System.tmp_dir!(), "nex_new_test_#{System.unique_integer([:positive])}")
    File.mkdir_p!(tmp_dir)

    on_exit(fn ->
      restore_env("NEX_NEW_SKIP_DEPS", original_skip)
      File.rm_rf!(tmp_dir)
    end)

    {:ok, tmp_dir: tmp_dir}
  end

  test "generates the basic starter by default", %{tmp_dir: tmp_dir} do
    project_path = generate_project(tmp_dir, "basic_app")

    assert File.exists?(Path.join(project_path, "src/pages/index.ex"))
    assert File.exists?(Path.join(project_path, "src/pages/_app.ex"))
    assert File.exists?(Path.join(project_path, "src/pages/_document.ex"))
    assert File.exists?(Path.join(project_path, "src/api/hello.ex"))
    refute File.exists?(Path.join(project_path, "src/layouts.ex"))
    refute File.exists?(Path.join(project_path, "src/pages/dashboard.ex"))
    refute File.exists?(Path.join(project_path, "db"))
    assert_ai_onboarding_files(project_path)
    assert_page_contract(project_path, [])
    page = File.read!(Path.join(project_path, "src/pages/index.ex"))
    assert page =~ "use Nex.Page"
    assert page =~ ~s(phx-click="increment")
    assert page =~ ~s(phx-click="reset")

    mix_exs = File.read!(Path.join(project_path, "mix.exs"))

    assert mix_exs =~
             ~s|{:nex_core, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "framework"}|

    refute mix_exs =~ "{:nex_base,"

    doc = File.read!(Path.join(project_path, "src/pages/_document.ex"))
    assert doc =~ "BasicApp.Pages.Document"
    refute doc =~ "htmx.org"

    readme = File.read!(Path.join(project_path, "README.md"))
    assert readme =~ "_document.ex"
    assert readme =~ "_app.ex"
    assert readme =~ ".agents/skills/nex-project/SKILL.md"
    refute readme =~ "src/layouts.ex"

    agents = File.read!(Path.join(project_path, "AGENTS.md"))
    assert agents =~ ".agents/skills/nex-project/SKILL.md"
    refute agents =~ "Critical Anti-Patterns"

    skill = File.read!(Path.join(project_path, ".agents/skills/nex-project/SKILL.md"))
    assert skill =~ "name: nex-project"
    assert skill =~ "Nex.Req"
    assert skill =~ "req.body"
  end

  test "generates a production build with cached dependencies", %{tmp_dir: tmp_dir} do
    project = generate_project(tmp_dir, "production_app")
    dockerfile = File.read!(Path.join(project, "Dockerfile"))
    ignore = File.read!(Path.join(project, ".dockerignore")) |> String.split()

    assert dockerfile =~ "ENV MIX_ENV=prod"

    assert dockerfile =~
             "COPY mix.exs mix.lock* ./\nRUN mix deps.get --only prod && mix deps.compile"

    assert dockerfile =~ "COPY . .\nRUN mix nex.build && mix release"
    assert dockerfile =~ "COPY --from=builder /app/_build/prod/rel/production_app ./"
    assert dockerfile =~ ~s(CMD ["bin/production_app", "start"])

    for pattern <- ~w(.env .env.* db/*.db* test/ deps/ _build/ .agents/) do
      assert pattern in ignore
    end

    refute "src/" in ignore
  end

  test "rejects the removed frontend option", %{tmp_dir: tmp_dir} do
    assert_raise Mix.Error, ~r/Unknown option\(s\): --frontend/, fn ->
      generate_project(tmp_dir, "unknown_frontend", ["--frontend", "htmx"])
    end

    refute File.exists?(Path.join(tmp_dir, "unknown_frontend"))
  end

  test "generates the saas starter with auth, data, and req-based actions", %{tmp_dir: tmp_dir} do
    project_path = generate_project(tmp_dir, "saas_app", ["--starter", "saas"])

    assert File.exists?(Path.join(project_path, "db/.gitkeep"))
    assert File.exists?(Path.join(project_path, "src/accounts.ex"))
    assert File.exists?(Path.join(project_path, "src/data.ex"))
    assert File.exists?(Path.join(project_path, "src/workspace.ex"))
    assert File.exists?(Path.join(project_path, "src/pages/dashboard.ex"))
    assert File.exists?(Path.join(project_path, "src/plugs/require_auth.ex"))
    assert File.exists?(Path.join(project_path, "src/api/health.ex"))
    assert_ai_onboarding_files(project_path)

    assert_page_contract(project_path, [
      "/api/archive_project",
      "/api/complete_task",
      "/api/create_project",
      "/api/create_task",
      "/api/login",
      "/api/logout",
      "/api/signup",
      "/api/update_profile"
    ])

    mix_exs = File.read!(Path.join(project_path, "mix.exs"))

    assert mix_exs =~
             ~s|{:nex_core, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "framework"}|

    assert mix_exs =~
             ~s|{:nex_base, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "nex_base"}|

    assert mix_exs =~ "{:ecto_sqlite3,"
    assert mix_exs =~ "{:pbkdf2_elixir,"

    application = File.read!(Path.join(project_path, "src/application.ex"))
    assert application =~ "Nex.Config.configure(plugs: ["
    refute application =~ "Application.put_env(:nex_core"
    assert application =~ "NexBase.init("

    dashboard = File.read!(Path.join(project_path, "src/pages/dashboard.ex"))
    assert dashboard =~ ~s(action="/api/create_project")
    assert dashboard =~ ~s(name="project_id")

    assert File.read!(Path.join(project_path, "src/api/archive_project.ex")) =~
             ~s(req.body["project_id"])

    assert File.read!(Path.join(project_path, "src/api/signup.ex")) =~
             "Accounts.register_user(req.body)"

    for file <-
          ~w(login signup logout create_project archive_project create_task complete_task update_profile) do
      endpoint = File.read!(Path.join(project_path, "src/api/#{file}.ex"))
      assert endpoint =~ "def post(req)"
      assert endpoint =~ "Nex.CSRF.validate(req)"
    end

    flash_component = File.read!(Path.join(project_path, "src/components/flash.ex"))
    assert flash_component =~ "Map.put(assigns, :flash, flash)"
    refute flash_component =~ "assign(assigns, :flash"

    layouts = File.read!(Path.join(project_path, "src/pages/_app.ex"))
    assert layouts =~ ":if={@current_user}"
    refute layouts =~ "<%= if"

    document = File.read!(Path.join(project_path, "src/pages/_document.ex"))
    assert document =~ "<!DOCTYPE html>"
    assert document =~ "Pages.Document"

    agents = File.read!(Path.join(project_path, "AGENTS.md"))
    assert agents =~ ".agents/skills/nex-project/SKILL.md"
    refute agents =~ "def save(req) do"
    refute agents =~ "single source of truth"

    skill = File.read!(Path.join(project_path, ".agents/skills/nex-project/SKILL.md"))
    assert skill =~ "def post(req) do"
    assert skill =~ ~s'(req.body || %{})["name"]'
    assert skill =~ "layout, do: :none"

    env_example = File.read!(Path.join(project_path, ".env.example"))
    assert env_example =~ "DATABASE_URL=sqlite://db/saas_app_dev.db"
  end

  test "Git projects build from their own directory and keep the lockfile", %{tmp_dir: dir} do
    for starter <- ["basic", "saas"] do
      project = generate_project(dir, "demo_#{starter}", ["--starter", starter])
      read = fn file -> File.read!(Path.join(project, file)) end
      refute read.("mix.exs") =~ "NEX_CHECKOUT"
      refute read.(".gitignore") =~ "mix.lock"
      refute read.(".dockerignore") =~ "mix.lock"
      assert read.("Dockerfile") =~ "COPY mix.exs mix.lock* ./"
      assert read.("Dockerfile") =~ "build-base git"
      refute read.("Dockerfile") =~ "nex_source"
      refute read.("README.md") =~ "--build-context"
      assert read.("README.md") =~ "Commit `mix.lock`"
      assert read.("README.md") =~ "docker build -t demo_#{starter} ."
    end
  end

  test "checkout paths stay relative and support Docker builds", %{tmp_dir: dir} do
    root = Path.expand("../../../..", __DIR__)
    project = generate_project(dir, "demo", ["--local", root, "--starter", "saas"])
    relative = Path.relative_to(root, File.cd!(project, &File.cwd!/0), force: true)
    mix_exs = File.read!(Path.join(project, "mix.exs"))
    assert mix_exs =~ inspect(relative)
    assert mix_exs =~ ~s|{:nex_core, path: Path.join(checkout, "framework")}|
    assert mix_exs =~ ~s|{:nex_base, path: Path.join(checkout, "nex_base")}|
    refute mix_exs =~ "git:"

    assert File.read!(Path.join(project, "Dockerfile")) =~ "COPY --from=nex_source /nex_base/lib"

    assert File.read!(Path.join(project, "README.md")) =~
             "--build-context nex_source='#{relative}'"
  end

  test "invalid checkout fails before creating a project", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/Invalid --local checkout/, fn ->
      generate_project(dir, "demo", ["--local", dir])
    end

    refute File.exists?(Path.join(dir, "demo"))
  end

  test "rejects unknown starters", %{tmp_dir: tmp_dir} do
    assert_raise Mix.Error, ~r/Unknown starter/, fn ->
      capture_io(fn ->
        Mix.Tasks.Nex.New.run(["bad_app", "--starter", "unknown", "--path", tmp_dir])
      end)
    end
  end

  defp generate_project(tmp_dir, name, extra_args \\ []) do
    args = [name, "--path", tmp_dir | extra_args]

    capture_io(fn ->
      Mix.Tasks.Nex.New.run(args)
    end)

    Path.join(tmp_dir, name)
  end

  defp assert_ai_onboarding_files(project_path) do
    assert File.exists?(Path.join(project_path, "AGENTS.md"))
    assert File.exists?(Path.join(project_path, ".agents/skills/nex-project/SKILL.md"))

    assert File.exists?(Path.join(project_path, ".agents/skills/nex-project/agents/openai.yaml"))
  end

  defp assert_page_contract(project_path, expected_action_paths) do
    sources = Path.wildcard(Path.join(project_path, "src/**/*.ex"))
    docs = ~w(README.md AGENTS.md .agents/skills/nex-project/SKILL.md)

    legacy =
      ~r/\bNex\.Res\b|\{:(?:redirect|refresh),|:(?:empty|not_found)\b|mount\(_params\)|Datastar/i

    for file <- sources ++ Enum.map(docs, &Path.join(project_path, &1)) do
      refute File.read!(file) =~ legacy, "legacy Nex pattern in #{file}"
    end

    source = Enum.map_join(sources, "\n", &File.read!/1)

    mounts = Regex.scan(~r/def mount\(([^)]*)\)/, source, capture: :all_but_first)
    assert mounts != []
    assert Enum.all?(mounts, fn [arg] -> arg in ["", "req", "_req"] end)

    paths =
      ~r/action="([^"]+)"/
      |> Regex.scan(source, capture: :all_but_first)
      |> List.flatten()
      |> Enum.sort()

    assert paths == expected_action_paths
  end

  defp restore_env(key, nil), do: System.delete_env(key)
  defp restore_env(key, value), do: System.put_env(key, value)
end
