defmodule Dashboard.Pages.Signup do
  use Nex
  alias Dashboard.Accounts

  def mount(_req),
    do: %{title: "Create account", current_user: Accounts.current_user(), flash: Flash.pop_all()}

  def render(assigns) do
    ~H"""
    <section class="account card">
      <h1>Create account</h1>
      <Dashboard.Components.Flash.messages flash={@flash} />
      <p :if={@current_user}>Already signed in. <a href="/dashboard">View projects</a></p>
      <form :if={!@current_user} action="/api/signup" method="post">

        <label>Name<input type="text" name="name" autocomplete="name" minlength="2" maxlength="80" required /></label>

        <label>Email<input type="email" name="email" autocomplete="email" required /></label>
        <label>Password<input type="password" name="password" minlength="8" autocomplete="new-password" required /></label>

        <span class="muted">Use at least 8 characters.</span>

        <button class="primary">Create account</button>
      </form>
    </section>
    """
  end
end
