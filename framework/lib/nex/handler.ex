defmodule Nex.Handler do
  @moduledoc "Request handler that dispatches to Pages and API modules."

  require Logger

  alias Nex.Handler.{Dispatch, Errors, Lifecycle}
  @doc "Handle incoming request"
  def handle(conn) do
    conn = Lifecycle.prepare(conn)
    try do
      method = method_atom(conn.method)
      path = conn.path_info
      conn = Nex.Middleware.run(conn)
      if conn.halted, do: conn, else: Dispatch.route(conn, method, path)
    rescue
      error ->
        Logger.error(
          "Unhandled error: #{inspect(error)}\n#{Exception.format_stacktrace(__STACKTRACE__)}"
        )
        Process.put(:nex_last_stacktrace, __STACKTRACE__)
        Errors.send_error_page(conn, 500, "Internal Server Error", error)
    catch
      kind, reason ->
        Logger.error("Caught #{kind}: #{inspect(reason)}")
        Process.put(:nex_last_stacktrace, __STACKTRACE__)
        Errors.send_error_page(conn, 500, "Internal Server Error", reason)
    end
  end

  @known_methods [:get, :post, :put, :patch, :delete, :head, :options, :connect, :trace]
  for method <- @known_methods do
    defp method_atom(unquote(String.upcase(Atom.to_string(method)))), do: unquote(method)
  end
  defp method_atom(method) do
    case Nex.Utils.safe_to_existing_atom(String.downcase(method)) do
      {:ok, atom} when atom in @known_methods -> atom
      _ -> :get
    end
  end
end
