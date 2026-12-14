defmodule Blog.Pages.Index do
  use Nex
  def render_mode, do: {:revalidate, 60}
  def mount(_req), do: %{title: "Recent writing", posts: Enum.take(Blog.Posts.all(), 3)}
  def render(assigns), do: Blog.Listing.render(assigns)
  def head(assigns), do: Blog.Listing.head(assigns)
end
