defmodule Nex.Router do
  @moduledoc "Router that discovers and dispatches routes from src/ directory."

  use Plug.Router

  plug(Plug.Logger)

  @parsers Plug.Parsers.init(
             parsers: [:urlencoded, :multipart, :json],
             pass: ["*/*"],
             json_decoder: Jason
           )

  plug(:parse_request)
  plug(:match)
  plug(:dispatch)

  defp parse_request(conn, _) do
    Plug.Parsers.call(conn, @parsers)
  rescue
    e in [
      Plug.Parsers.ParseError,
      Plug.Parsers.BadEncodingError,
      Plug.Parsers.RequestTooLargeError,
      Plug.Parsers.UnsupportedMediaTypeError,
      Plug.Conn.InvalidQueryError
    ] ->
      status = Plug.Exception.status(e)

      Nex.Handler.Errors.send_error_page(
        conn,
        status,
        Plug.Conn.Status.reason_phrase(status),
        nil
      )
      |> halt()
  end

  match _ do
    Nex.Handler.handle(conn)
  end
end
