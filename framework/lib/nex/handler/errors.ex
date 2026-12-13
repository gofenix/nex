defmodule Nex.Handler.Errors do
  @moduledoc "Renders error responses for HTML, HTMX, and API requests."

  import Plug.Conn
  alias Nex.Handler.Layout

  @library_prefixes ~w(Elixir.Phoenix Elixir.Plug Elixir.Bandit Elixir.Nex.)
  @styles """
  <style>
    body { margin: 0; font: 15px system-ui, sans-serif; background: #101010; color: #e8e8e8; }
    .header, .content { padding: 24px 32px; }
    .header { background: #1a0000; border-bottom: 2px solid #c33; }
    .content { max-width: 960px; margin: auto; }
    .status-badge, .section-title { font-weight: bold; }
    .status-badge { color: white; background: #c33; padding: 2px 8px; width: fit-content; }
    .error-title, .exception-type { color: #ff6b6b; font-weight: bold; }
    .error-title { font-size: 28px; }
    .error-message, .section-title, .req-key, .frame-line { color: #aaa; }
    .section { margin-bottom: 24px; }
    .card { background: #1a1a1a; border-radius: 8px; overflow: auto; }
    .card-body, .frame { padding: 8px 16px; }
    pre { white-space: pre-wrap; overflow-wrap: anywhere; }
    .exception-msg { color: #ffd93d; }
    .frame, .req-row { display: flex; gap: 12px; }
    .frame-app { background: #1a1a2e; }
    .frame-file, .back-link { color: #7eb8f7; }
    .frame-file { flex: 1; }
    .frame-func, .req-val { font-family: monospace; }
    .req-key { min-width: 100px; }
  </style>
  """

  def send_json_error(conn, status, message), do: send_json(conn, status, %{error: message})
  @doc false
  def send_json(conn, status, data) do
    conn |> put_resp_content_type("application/json") |> send_resp(status, Jason.encode!(data))
  end
  def send_error_page(conn, status, message, error) do
    if match?(["api" | _], conn.path_info) or
         Enum.any?(get_req_header(conn, "accept"), &String.contains?(&1, "application/json")) do
      send_json_error(conn, status, message)
    else
      html =
        if not Nex.HTMX.request?(conn),
          do: build_error_page(conn, status, message, error),
          else: htmx_error(status, message)
      conn |> put_resp_content_type("text/html") |> send_resp(status, html)
    end
  end
  defp htmx_error(status, message) do
    """
    <div class="p-4 bg-red-100 border border-red-400 text-red-700 rounded">
      <strong>Error #{status}:</strong> #{html_escape(message)}
    </div>
    """
  end
  defp build_error_page(conn, status, message, error) do
    name = "#{Nex.Config.app_module()}.Pages.Error#{status}"
    case Nex.Utils.safe_to_existing_module(name) do
      {:ok, module} -> convention_error(module, conn, status, message, error)
      :error -> fallback_error(conn, status, message, error)
    end
  end
  defp convention_error(module, conn, status, message, error) do
    assigns = %{status: status, message: message, title: "#{status} — #{message}"}
    Layout.error(module, assigns, module.render(assigns))
  rescue
    _ -> fallback_error(conn, status, message, error)
  end
  defp fallback_error(conn, status, message, error) do
    case Nex.Config.error_page_module() do
      nil -> build_default_error_page(conn, status, message, error)
      module -> render_custom(module, conn, status, message, error)
    end
  end
  defp render_custom(module, conn, status, message, error) do
    module.render_error(conn, status, message, error)
  rescue
    _ -> build_default_error_page(conn, status, message, error)
  end
  defp build_default_error_page(conn, status, message, error) do
    is_dev = Nex.Config.dev?()
    summary =
      if is_dev,
        do: "Development mode — full error details below",
        else: "An unexpected error occurred"
    details =
      if is_dev and error != nil,
        do: [exception_section(error), stacktrace_section(), request_section(conn)],
        else: []
    details = IO.iodata_to_binary(details)
    title = "#{status} — #{message}"
    message = html_escape(message)
    body = """
    <div class="header">
      <div class="status-badge">#{status}</div>
      <div class="error-title">#{message}</div>
      <div class="error-message">#{summary}</div>
    </div>
    <div class="content">
      #{details}
      <a href="/" class="back-link">← Back to Home</a>
    </div>
    """
    Layout.default_document(body, title, @styles)
  end
  defp section(title, body) do
    """
    <div class="section">
      <div class="section-title">#{title}</div>
      <div class="card">#{body}</div>
    </div>
    """
  end
  defp exception_section(error) do
    {type, msg} =
      case error do
        %{__struct__: mod, message: m} -> {inspect(mod), m}
        %{__struct__: mod} -> {inspect(mod), inspect(error)}
        _ -> {"RuntimeError", inspect(error, pretty: true)}
      end
    section("Exception", """
    <div class="card-body">
      <pre><span class="exception-type">#{html_escape(type)}</span>
    <span class="exception-msg">#{html_escape(msg)}</span></pre>
    </div>
    """)
  end
  defp stacktrace_section do
    stack = Process.get(:nex_last_stacktrace, [])
    title = ~s|Stacktrace <span style="font-weight:400">(app frames highlighted)</span>|
    if stack == [],
      do: "",
      else: section(title, stack |> Enum.take(15) |> Enum.map_join(&stack_frame/1))
  end
  defp stack_frame({mod, fun, arity, info}) do
    file = Keyword.get(info, :file, "unknown")
    line = Keyword.get(info, :line, 0)
    module = inspect(mod)
    class =
      if String.starts_with?(module, @library_prefixes), do: "frame", else: "frame frame-app"
    """
    <div class="#{class}">
      <span class="frame-file">#{html_escape(file)}</span>
      <span class="frame-line">:#{line}</span>
      <span class="frame-func">#{html_escape(module)}.#{html_escape("#{fun}/#{arity}")}</span>
    </div>
    """
  end
  defp stack_frame(entry) do
    ~s(<div class="frame"><span class="frame-file">#{html_escape(inspect(entry))}</span></div>)
  end
  defp request_section(conn) do
    rows = [
      {"Method", conn.method},
      {"Path", conn.request_path},
      {"Params", inspect_params(conn.params)},
      {"Host", conn.host}
    ]
    rows_html =
      Enum.map_join(rows, fn {key, value} ->
        ~s(<div class="req-row"><span class="req-key">#{key}</span><span class="req-val">#{html_escape(value)}</span></div>)
      end)
    section("Request", ~s(<div class="card-body">#{rows_html}</div>))
  end
  defp inspect_params(%Plug.Conn.Unfetched{}), do: "(unfetched)"
  defp inspect_params(params), do: inspect(params, pretty: true, limit: 10)
  defp html_escape(text),
    do: text |> to_string() |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
end
