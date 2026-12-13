defmodule PageTestApp.Pages.Index do
  use Nex

  def mount(_req), do: %{title: "Home"}
  def render(assigns), do: {:safe, "<h1>#{assigns.title}</h1>"}

  def increment(_req) do
    Nex.html("<p>incremented</p>")
  end

  def redirect_action(_req), do: Nex.redirect("/home")

  def refresh_action(_req), do: Nex.refresh()

  def empty_action(_req), do: Nex.empty()

  def json_action(_req), do: Nex.json(%{ok: true})

  def response_action(req), do: PageTestApp.Api.Response.get(req)
end
