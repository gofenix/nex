defmodule Dashboard.Pages.App do
  use Nex

  def render(assigns) do
    ~H"""
    <header>
      <nav>

        <a class="brand" href={if @current_user, do: "/dashboard", else: "/"}>Workspace</a>
        <a :if={@current_user} href="/dashboard" aria-current={if @title == "Projects", do: "page"}>Projects</a>
        <a :if={@current_user} href="/settings" aria-current={if @title == "Settings", do: "page"}>Settings</a>
        <form :if={@current_user} action="/api/logout" method="post">
          <button>Logout</button>
        </form>
        <a :if={!@current_user} href="/login">Log in</a>
        <a :if={!@current_user} href="/signup" class="button primary">Create account</a>

      </nav>
    </header>
    <main>{raw(@inner_content)}</main>
    """
  end
end
