defmodule NexWebsite.Api.Posts do
  use Nex

  def get(_req) do
    Nex.json(%{posts: Enum.map(NexWebsite.DemoPosts.all(), &Map.delete(&1, :paragraphs))})
  end
end
