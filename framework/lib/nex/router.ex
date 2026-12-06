defmodule Nex.Router do
  @moduledoc "Router that discovers and dispatches routes from src/ directory."

  use Plug.Router

  plug(Plug.Logger)

  plug(Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Jason
  )

  plug(:match)
  plug(:dispatch)

  match _ do
    Nex.Handler.handle(conn)
  end
end
