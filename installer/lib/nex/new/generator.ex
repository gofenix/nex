defmodule Nex.New.Generator do
  @moduledoc false

  alias Nex.New.Template

  def create_project(path, assigns, starter) do
    Template.project_dirs(path, starter)
    |> Enum.each(fn dir ->
      File.mkdir_p!(dir)
      Mix.shell().info("  Created: #{dir}/")
    end)

    Template.project_files(assigns, starter)
    |> Enum.each(fn {file, content} ->
      full_path = Path.join(path, file)
      File.mkdir_p!(Path.dirname(full_path))
      File.write!(full_path, content)
      Mix.shell().info("  Created: #{full_path}")
    end)
  end
end
