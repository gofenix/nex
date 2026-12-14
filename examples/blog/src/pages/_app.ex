defmodule Blog.Pages.App do
  use Nex

  def render(assigns) do
    ~H"""
    <header>
      <a class="masthead" href="/">Fieldnotes</a>
      <nav><a href="/posts">Posts</a><a href="/about">About</a></nav>
    </header>
    <main>{raw(@inner_content)}</main>
    <footer>Fieldnotes <a href="/api/posts">JSON feed ↗</a></footer>
    """
  end
end
