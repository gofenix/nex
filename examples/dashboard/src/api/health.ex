defmodule Dashboard.Api.Health do
  use Nex

  def get(_req) do
    case NexBase.sql("SELECT 1 AS ok", []) do
      {:ok, _rows} ->
        Nex.json(%{ok: true, service: "dashboard", database: "ready"})

      {:error, _} ->
        Nex.json(%{ok: false, database: "unavailable"}, status: 503)
    end
  end
end
