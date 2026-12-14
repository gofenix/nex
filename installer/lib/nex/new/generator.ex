defmodule Nex.New.Generator do
  @moduledoc false

  alias Nex.New.Template

  def create_project(path, assigns, starter) do
    Template.project_dirs(path, starter)
    |> Enum.each(fn dir ->
      File.mkdir_p!(dir)
    end)

    assigns =
      if assigns[:local] do
        relative = Path.relative_to(assigns.local, File.cd!(path, &File.cwd!/0), force: true)
        %{assigns | local: relative}
      else
        assigns
      end

    Template.project_files(assigns, starter)
    |> Enum.each(fn {file, content} ->
      full_path = Path.join(path, file)
      File.mkdir_p!(Path.dirname(full_path))
      File.write!(full_path, content)
    end)
  end
end
