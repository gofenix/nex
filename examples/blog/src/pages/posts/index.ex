defmodule Blog.Pages.Posts.Index do
  use Nex
  def render_mode, do: {:revalidate, 60}
  def mount(_req), do: %{title: "All posts", posts: Blog.Posts.all()}
  def render(assigns), do: Blog.Listing.render(assigns)
  def head(assigns), do: Blog.Listing.head(assigns)
end
