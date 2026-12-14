defmodule Blog.Listing do
  use Nex

  def head(assigns) do
    ~H"""
    <meta name="description" content={"#{@title} on Fieldnotes, a journal about writing and building software."} />
    """
  end

  def render(assigns) do
    ~H"""
    <h1>{@title}</h1>
    <article :for={post <- @posts}>
      <.byline post={post} />
      <h2><a href={"/posts/#{post.slug}"}>{post.title}</a></h2>
      <p>{post.summary}</p>
    </article>
    """
  end

  def byline(assigns) do
    ~H"""
    <div class="byline">
      <time datetime={Date.to_iso8601(@post.date)}>{format_date(@post.date)}</time>
      <a :for={tag <- @post.tags} href={"/tags/#{tag}"}>#{tag}</a>
    </div>
    """
  end
end
