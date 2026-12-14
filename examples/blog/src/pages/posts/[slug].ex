defmodule Blog.Pages.Posts.Slug do
  use Nex
  def render_mode, do: :static
  def paths, do: for(post <- Blog.Posts.all(), do: %{"slug" => post.slug})

  def mount(req) do
    post = Enum.find(Blog.Posts.all(), &(&1.slug == req.query["slug"]))
    %{title: post.title, post: post, html: Earmark.as_html!(post.markdown)}
  end

  def head(assigns) do
    ~H"""
    <meta name="description" content={@post.summary} />
    <meta property="og:type" content="article" />
    <meta property="og:title" content={@title} />
    <meta property="og:description" content={@post.summary} />
    <link rel="canonical" href={"/posts/#{@post.slug}"} />
    """
  end

  def render(assigns) do
    ~H"""
    <article class="story">
      <Blog.Listing.byline post={@post} />
      <h1>{@title}</h1>
      <p>{@post.summary}</p>
      {raw(@html)}
    </article>
    <a href="/posts">← All posts</a>
    """
  end
end
