defmodule Nex.New.Template do
  @moduledoc false
  alias Nex.New.Legacy
  require EEx

  @common [
    {"test/test_helper.exs", "test_helper.exs"},
    {"mix.exs", "mix.exs"},
    {"src/application.ex", "application.ex"},
    {"src/pages/_app.ex", "_app.ex"},
    {"src/pages/_document.ex", "_document.ex"}
  ]
  @basic [
    {"test/counter_test.exs", "basic/counter_test.exs"},
    {"src/pages/index.ex", "basic/index.ex"},
    {"priv/static/starter.css", "basic/starter.css"},
    {"src/api/hello.ex", "basic/hello.ex"},
    {"src/components/card.ex", "basic/card.ex"}
  ]
  @saas [
    {"src/data.ex", "saas/data.ex"},
    {"src/accounts.ex", "saas/accounts.ex"},
    {"src/workspace.ex", "saas/workspace.ex"},
    {"src/plugs/require_auth.ex", "saas/require_auth.ex"},
    {"src/components/flash.ex", "saas/flash.ex"},
    {"src/pages/index.ex", "saas/index.ex"},
    {"src/pages/login.ex", "saas/auth.ex", %{signup?: false}},
    {"src/pages/signup.ex", "saas/auth.ex", %{signup?: true}},
    {"src/pages/dashboard.ex", "saas/dashboard.ex"},
    {"src/pages/settings.ex", "saas/settings.ex"},
    {"src/api/projects.ex", "saas/projects.ex"},
    {"src/api/update_profile.ex", "saas/update_profile.ex"},
    {"src/api/create_task.ex", "saas/task.ex", %{operation: "create_task"}},
    {"src/api/complete_task.ex", "saas/task.ex", %{operation: "complete_task"}},
    {"priv/static/workspace.css", "saas/workspace.css"},
    {"src/api/health.ex", "saas/health.ex"},
    {"src/api/login.ex", "saas/session.ex", %{signup?: false}},
    {"src/api/signup.ex", "saas/session.ex", %{signup?: true}},
    {"src/api/logout.ex", "saas/logout.ex"},
    {"src/api/create_project.ex", "saas/project.ex", %{operation: "create_project"}},
    {"src/api/archive_project.ex", "saas/project.ex", %{operation: "archive_project"}},
    {"test/workspace_test.exs", "saas/workspace_test.exs"},
    {"db/.gitkeep", nil}
  ]
  @skill_dir Path.dirname(Legacy.project_skill_path())
  @support [
    {".gitignore", ".gitignore"},
    {".dockerignore", ".dockerignore"},
    {"Dockerfile", "Dockerfile"},
    {".env.example", "env.example"},
    {".formatter.exs", ".formatter.exs"},
    {"README.md", "README.md"},
    {"AGENTS.md", "AGENTS.md"},
    {Legacy.project_skill_path(), "SKILL.md"},
    {"#{@skill_dir}/agents/openai.yaml", "openai.yaml"}
  ]

  # Embed the templates so the archive can generate projects from any directory.
  for file <-
        Enum.uniq(
          for entry <- @common ++ @basic ++ @saas ++ @support, file = elem(entry, 1), do: file
        ) do
    if file do
      template = Path.join([__DIR__, "templates", file <> ".eex"])
      @external_resource template
      if file in ~w(test_helper.exs .gitignore .dockerignore .formatter.exs openai.yaml saas/workspace.css basic/starter.css) do
        defp render(unquote(file), _assigns), do: unquote(File.read!(template))
      else
        name = String.to_atom(file)
        EEx.function_from_file(:defp, name, template, [:assigns])
        defp render(unquote(file), assigns), do: unquote(name)(assigns)
      end
    end
  end

  @assets (for file <- Path.wildcard(Path.join(__DIR__, "templates/static/**/*")),
               File.regular?(file) do
             @external_resource file
             {Path.join(
                "priv/static",
                Path.relative_to(file, Path.join(__DIR__, "templates/static"))
              ), File.read!(file)}
           end)

  def project_dirs(path, starter) do
    dirs =
      case starter do
        :basic -> ~w(src src/pages src/api src/components)
        :saas -> ~w(db src src/api src/components src/pages src/plugs)
      end

    [
      path
      | Enum.map(
          dirs ++ [".agents", ".agents/skills", @skill_dir, "#{@skill_dir}/agents"],
          &Path.join(path, &1)
        )
    ]
  end

  def project_files(assigns, starter) when starter in [:basic, :saas] do
    assigns =
      Map.merge(assigns, %{
        saas?: starter == :saas,
        local: assigns[:local],
        version: Legacy.nex_core_version(),
        database_url: "sqlite://db/#{assigns.app_name}_dev.db"
      })

    entries = @common ++ if(starter == :saas, do: @saas, else: @basic) ++ @support

    @assets ++
      Enum.map(entries, fn
        {path, nil} -> {path, ""}
        {path, file} -> {path, render(file, assigns)}
        {path, file, extra} -> {path, render(file, Map.merge(assigns, extra))}
      end)
  end
end
