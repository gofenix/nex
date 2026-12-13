defmodule PageTestApp.Pages.Action do
  use Nex

  def mount(_req), do: %{count: 0}
  def render(assigns), do: "Count: #{assigns.count}"

  def increment(_req) do
    Nex.html("<p>incremented</p>")
  end

  def redirect_action(_req), do: Nex.redirect("/home")

  def refresh_action(_req), do: Nex.refresh()

  def empty_action(_req), do: Nex.empty()

  def json_action(_req), do: Nex.json(%{ok: true})
end
