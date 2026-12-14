defmodule NexWebsite.Components.Footer do
  use Nex

  def render(assigns) do
    ~H"""
    <footer class="site-footer">
      <div class="wrap">
        <a class="wordmark" href="/"><span aria-hidden="true">N</span>Nex</a>
        <a href="/docs">Documentation</a>
        <a href="https://github.com/gofenix/nex">GitHub</a>
      </div>
    </footer>
    """
  end
end
