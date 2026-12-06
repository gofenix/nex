defmodule PageTestApp.Api.Users.Id do
  def post(%Nex.Req{} = req), do: Nex.json(%{query: req.query, body: req.body})
  def put(req), do: post(req)
  def patch(req), do: post(req)
end
