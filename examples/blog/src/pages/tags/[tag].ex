defmodule Blog.Pages.Tags.Tag do
  use Nex
  def render_mode, do: :static
  def paths, do: for(tag <- Blog.Posts.tags(), do: %{"tag" => tag})

  def mount(req) do
    tag = req.query["tag"]
    %{title: "Tagged “#{tag}”", posts: Enum.filter(Blog.Posts.all(), &(tag in &1.tags))}
  end

  def render(assigns), do: Blog.Listing.render(assigns)
  def head(assigns), do: Blog.Listing.head(assigns)
end
