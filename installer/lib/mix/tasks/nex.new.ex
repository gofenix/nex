defmodule Mix.Tasks.Nex.New do
  @moduledoc """
  Creates a new Nex project.

  Install the generator from Git with:

      mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer

  ## Usage

      mix nex.new my_app                 # default: basic starter
      mix nex.new my_app --starter saas
      mix nex.new my_app --path ~/projects

  ## Options

      --local PATH         Use a Nex source checkout for framework dependencies
      --path PATH          Directory to create project in (default: current directory)
      --starter STARTER    Project template to generate (default: basic)
                          basic = minimal scaffold for learning Nex
                          saas  = auth + database + dashboard starter

  Nex dependencies use the main branch on GitHub. Commit the generated
  `mix.lock` to keep builds reproducible. Use `--local /path/to/nex`
  to work against a local checkout instead.
  """

  use Mix.Task

  alias Nex.New.{Generator, Messages, Options}

  @shortdoc "Create a new Nex project"

  def run(args) do
    %{
      assigns: assigns,
      name: name,
      project_path: project_path,
      base_path: base_path,
      starter: starter
    } =
      Options.parse!(args)

    Mix.shell().info("Creating Nex project: #{name}#{Options.starter_label(starter)}")
    Generator.create_project(project_path, assigns, starter)
    maybe_init_git(project_path)
    maybe_install_deps(project_path, name, base_path, starter)
  end

  defp maybe_init_git(project_path) do
    if System.find_executable("git") do
      Mix.shell().info("Initializing Git repository...")

      case System.cmd("git", ["init"], cd: project_path, stderr_to_stdout: true) do
        {_, 0} -> :ok
        {error, _} -> Mix.shell().error("Git init failed: #{error}")
      end
    end
  end

  defp maybe_install_deps(project_path, name, base_path, starter) do
    if Options.skip_deps_install?() do
      Mix.shell().info(Messages.success_message(name, starter, false, base_path))
    else
      Mix.shell().info("Installing dependencies...")

      case System.cmd("mix", ["deps.get"], cd: project_path, stderr_to_stdout: true) do
        {_, 0} ->
          Mix.shell().info(Messages.success_message(name, starter, true, base_path))

        {error, _} ->
          display_path = if base_path == ".", do: name, else: Path.join(base_path, name)

          Mix.raise("""
          Could not install dependencies.

          Error: #{error}

          You can try installing manually:
              cd #{display_path}
              mix deps.get
          """)
      end
    end
  end
end
