defmodule NexWebsite.DemoPosts do
  @moduledoc false
  @pattern Path.expand("../../../examples/blog/priv/posts/*.md", __DIR__)
  @files Path.wildcard(@pattern)
  @posts (for file <- @files do
            @external_resource file
            ["# " <> title, date, tags, summary, body] =
              file |> File.read!() |> String.split(~r/\r?\n\r?\n/, parts: 5)

            %{
              slug: Path.basename(file, ".md"),
              title: title,
              date: date,
              tags: String.split(tags),
              summary: summary,
              paragraphs: String.split(body, ~r/\r?\n\r?\n/)
            }
          end)
         |> Enum.sort_by(& &1.date, :desc)

  def __mix_recompile__?, do: Path.wildcard(@pattern) != @files
  def all, do: @posts
end
