defmodule Blog.Posts do
  @moduledoc "Each local Markdown file starts with a title, date, tags and summary."
  def all do
    Application.app_dir(:blog, "priv/posts/*.md")
    |> Path.wildcard()
    |> Enum.map(&read/1)
    |> Enum.sort_by(& &1.date, {:desc, Date})
  end

  def tags, do: all() |> Enum.flat_map(& &1.tags) |> Enum.uniq()

  defp read(path) do
    ["# " <> title, date, tags, summary, markdown] =
      path |> File.read!() |> String.split(~r/\r?\n\r?\n/, parts: 5)

    %{
      title: title,
      slug: Path.basename(path, ".md"),
      date: Date.from_iso8601!(date),
      tags: String.split(tags),
      summary: summary,
      markdown: markdown
    }
  end
end
