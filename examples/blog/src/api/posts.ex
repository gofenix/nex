defmodule Blog.Api.Posts do
  use Nex

  def get(_req) do
    Nex.json(%{posts: Enum.map(Blog.Posts.all(), &Map.delete(&1, :markdown))})
  end
end
