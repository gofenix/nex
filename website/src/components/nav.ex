defmodule NexWebsite.Components.Nav do
  use Nex

  def render(assigns) do
    ~H"""
    <header class="site-header">
      <div class="wrap">
        <a class="wordmark" href="/"><span aria-hidden="true">N</span>Nex</a>
        <nav aria-label="Main" class="wide-nav"><.links /></nav>
        <a class="button" href="/getting_started">Get started</a>
        <details class="mobile-nav">
          <summary>Menu</summary>
          <nav aria-label="Mobile"><.links /></nav>
        </details>
      </div>
    </header>
    """
  end

  defp links(assigns) do
    ~H"""
    <a href="/features">Features</a>
    <a href="/docs">Docs</a>
    <a href="/#examples">Examples</a>
    <a href="https://github.com/gofenix/nex">GitHub</a>
    """
  end
end
