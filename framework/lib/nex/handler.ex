defmodule Nex.Handler do
  @moduledoc "Request handler that dispatches to Pages and API modules."

  require Logger

  alias Nex.Handler.{Dispatch, Errors, Lifecycle}

  @doc "Handle incoming request"
  def handle(conn) do
    conn = conn |> Lifecycle.prepare() |> safely(&Nex.Middleware.run/1)
    if conn.halted, do: conn, else: safely(conn, &dispatch/1)
  end

  @doc false
  def invoke(module, name, %Nex.Req{} = req) do
    {:ok, apply(module, name, [req])}
  catch
    :error, :function_clause ->
      if unmatched?(module, name, req, __STACKTRACE__),
        do: :bad_request,
        else: :erlang.raise(:error, :function_clause, __STACKTRACE__)
  end

  # Only the entry clause may reject the original request. A helper or recursive
  # call with different arguments is an application failure, even in tail position.
  defp unmatched?(module, name, req, [
         {module, name, [req], _},
         {__MODULE__, :invoke, 3, _} | _
       ]),
       do: true

  defp unmatched?(_, _, _, _), do: false

  # Render errors using the connection that entered this phase, including rewrites.
  defp safely(conn, fun) do
    fun.(conn)
  catch
    kind, reason ->
      Logger.error(Exception.format(kind, reason, __STACKTRACE__))
      Process.put(:nex_last_stacktrace, __STACKTRACE__)
      Errors.send_error_page(conn, 500, "Internal Server Error", reason) |> Plug.Conn.halt()
  end

  defp dispatch(conn) do
    case decode_segments(conn.path_info, []) do
      :error -> Errors.send_error_page(conn, 400, "Bad Request", nil)
      path -> route(conn, method_atom(conn.method), path)
    end
  end

  defp decode_segments([], acc), do: Enum.reverse(acc)

  defp decode_segments([raw | rest], acc) do
    if String.contains?(raw, "%") and Regex.match?(~r/%(?![0-9a-fA-F]{2})/, raw) do
      :error
    else
      segment = URI.decode(raw)
      if String.valid?(segment), do: decode_segments(rest, [segment | acc]), else: :error
    end
  end

  defp route(conn, method, ["api" | _] = path), do: Dispatch.route(conn, method, path)

  defp route(conn, method, path) when method in [:options, :unknown],
    do: Nex.Handler.Page.handle(conn, method, path)

  defp route(conn, :head, path), do: Dispatch.route(conn, :get, path)
  defp route(conn, method, path), do: Dispatch.route(conn, method, path)

  for method <- [:get, :post, :put, :patch, :delete, :head, :options] do
    defp method_atom(unquote(String.upcase(Atom.to_string(method)))), do: unquote(method)
  end

  defp method_atom(_), do: :unknown
end
