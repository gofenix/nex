defmodule Blog.Pages.About do
  use Nex
  def render_mode, do: :static
  def mount(_req), do: %{title: "About"}

  def head(assigns),
    do:
      ~H|<meta name="description" content="About Fieldnotes, an independent journal on software and writing." />|

  def render(assigns) do
    ~H"""
    <h1>About Fieldnotes</h1>
    <p>Fieldnotes is a collection of short essays on the tools we use to write and build software.</p>
    <p>The journal lives in a folder of Markdown files. Each essay has a permanent address and a handful of tags.</p>
    <a href="/posts">Browse the archive →</a>
    """
  end
end
