defmodule PageTestApp.Api.Health do
  use Nex

  def get(_req), do: Nex.json(%{status: "ok"})
  def post(_req), do: Nex.json(%{created: true}, status: 201)
end
