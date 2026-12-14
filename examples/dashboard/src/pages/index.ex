defmodule Dashboard.Pages.Index do
  use Nex

  def mount(_req) do
    %{
      title: "Dashboard · Workspace",
      current_user: Dashboard.Accounts.current_user(),
      flash: Flash.pop_all()
    }
  end

  def render(assigns) do
    ~H"""
    <section class="welcome">
      <Dashboard.Components.Flash.messages flash={@flash} />
      <h1>Projects and tasks in one place</h1>
      <p class="muted">Organize your work, track what’s next and check off completed tasks.</p>
      <a :if={@current_user} href="/dashboard" class="button primary">Open dashboard</a>
      <a :if={!@current_user} href="/signup" class="button primary">Create account</a>
    </section>
    """
  end
end
