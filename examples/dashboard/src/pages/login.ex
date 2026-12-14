defmodule Dashboard.Pages.Login do
  use Nex
  alias Dashboard.Accounts

  def mount(_req),
    do: %{title: "Log in", current_user: Accounts.current_user(), flash: Flash.pop_all()}

  def render(assigns) do
    ~H"""
    <section class="account card">
      <h1>Log in</h1>
      <Dashboard.Components.Flash.messages flash={@flash} />
      <p :if={@current_user}>Already signed in. <a href="/dashboard">View projects</a></p>
      <form :if={!@current_user} action="/api/login" method="post">

        <label>Email<input type="email" name="email" autocomplete="email" required /></label>
        <label>Password<input type="password" name="password" minlength="8" autocomplete="current-password" required /></label>

        <button class="primary">Log in</button>
      </form>
    </section>
    """
  end
end
