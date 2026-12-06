defmodule PageTestApp.Pages.Users.Id do
  def mount(%Nex.Req{} = req) do
    send(self(), {:mounted_request, req})
    %{id: req.query["id"]}
  end

  def render(assigns), do: "User #{assigns.id}"

  def save(%Nex.Req{} = req), do: Nex.json(%{query: req.query, body: req.body})
end
