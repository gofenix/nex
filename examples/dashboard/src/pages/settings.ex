defmodule Dashboard.Pages.Settings do
  use Nex

  def mount(_req) do
    %{title: "Settings", current_user: Dashboard.Accounts.current_user(), flash: Flash.pop_all()}
  end

  def render(assigns) do
    ~H"""
    <section class="account card">
      <h1>Settings</h1>
      <Dashboard.Components.Flash.messages flash={@flash} />
      <form action="/api/update_profile" method="post">
        <label>Display name<input type="text" name="name" value={@current_user["name"]} minlength="2" maxlength="80" required /></label>
        <label>Email<input type="email" value={@current_user["email"]} readonly /></label>
        <button class="primary">Save changes</button>
      </form>
    </section>
    """
  end
end
