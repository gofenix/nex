defmodule Blog.E2ETest do
  use NexExamplesTestSupport.Case, port: 48711

  test "recent posts, archive, Markdown, tags and JSON agree", %{client: client} do
    {home, _} = HTTP.get(client, "/")
    {archive, _} = HTTP.get(client, "/posts")
    {feed, _} = HTTP.get(client, "/api/posts")
    {about, _} = HTTP.get(client, "/about")
    for response <- [home, archive, about, feed], do: assert_status(response, 200)

    posts = HTTP.json_body(feed)["posts"]
    assert Enum.map(posts, & &1["date"]) == Enum.sort(Enum.map(posts, & &1["date"]), :desc)
    assert length(Floki.find(parse!(home.body), "article")) == 3
    assert length(Floki.find(parse!(archive.body), "article")) == length(posts)
    assert about.body =~ "About Fieldnotes"

    for post <- posts do
      path = "/posts/#{post["slug"]}"
      assert archive.body =~ path
      {story, _} = HTTP.get(client, path)
      assert_status(story, 200)
      assert first_attr(story.body, "link[rel=canonical]", "href") == path
      assert first_attr(story.body, "meta[name=description]", "content") == post["summary"]
      refute Map.has_key?(post, "markdown")
    end

    {story, _} = HTTP.get(client, "/posts/permanent-address")

    assert Floki.find(parse!(story.body), ".story h2") |> Floki.text() |> String.trim() ==
             "Give the page a name"

    {tag, _} = HTTP.get(client, "/tags/design")
    assert tag.body =~ "/posts/quiet-defaults"
    refute tag.body =~ "/posts/plain-files"

    for path <- ["/tags/missing", "/posts/missing"],
        do: assert_status(elem(HTTP.get(client, path), 0), 404)
  end
end
