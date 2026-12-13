defmodule Nex do
  @moduledoc "Nex - A minimalist Elixir web framework powered by HTMX."

  alias Nex.Response
  @doc "Unified macro for all Nex modules."
  defmacro __using__(_opts) do
    quote do
      import Phoenix.Component, only: [sigil_H: 2, render_slot: 1, render_slot: 2]
      import Phoenix.HTML, only: [raw: 1]
      import Nex.CSRF, only: [csrf_input_tag: 0, hx_headers: 0, meta_tag: 0, get_token: 0]
      import Nex.Helpers
      import Nex.HTMX
      alias Nex.Cookie
      alias Nex.Session
      alias Nex.Flash
    end
  end

  @type json_data :: map() | list() | String.t() | number() | boolean() | nil
  @type response_options :: [status: non_neg_integer(), headers: %{String.t() => String.t()}]
  @doc "Constructs a JSON response."
  @spec json(json_data(), response_options()) :: Response.t()
  def json(data, opts \\ [])
  def json(data, opts) when is_binary(data), do: raw_json(Jason.encode!(data), opts)
  def json(data, []), do: %Response{body: data}
  def json(data, opts), do: response(data, opts, "application/json")
  @doc "Sends an already encoded JSON document without encoding it again."
  @spec raw_json(binary(), response_options()) :: Response.t()
  def raw_json(encoded, opts \\ []) when is_binary(encoded),
    do: response(encoded, opts, "application/json")

  @doc "Constructs a text response."
  @spec text(String.t(), response_options()) :: Response.t()
  def text(text, opts \\ []), do: response(text, opts, "text/plain")
  @doc "Constructs an HTML response from a string or a rendered HEEx template."
  @spec html(String.t() | Phoenix.LiveView.Rendered.t(), response_options()) :: Response.t()
  def html(html, opts \\ []), do: response(html, opts, "text/html")
  @doc "Constructs an empty HTML response with status 200 by default."
  @spec empty(keyword()) :: Response.t()
  def empty(opts \\ []), do: response("", opts, Keyword.get(opts, :content_type, "text/html"))
  defp response(body, opts, content_type) do
    %Response{
      body: body,
      status: Keyword.get(opts, :status, 200),
      headers: Keyword.get(opts, :headers, %{}),
      content_type: content_type
    }
  end

  @doc "Constructs a redirect response."
  @spec redirect(String.t(), response_options()) :: Response.t()
  def redirect(to, opts \\ []) do
    empty(
      status: Keyword.get(opts, :status, 302),
      headers: Map.put(Keyword.get(opts, :headers, %{}), "location", to)
    )
  end

  @doc "Refreshes the current page on HTMX requests."
  @spec refresh(keyword()) :: Response.t()
  def refresh(opts \\ []) do
    headers = Map.put(Keyword.get(opts, :headers, %{}), "hx-refresh", "true")
    headers =
      case Keyword.get(opts, :to) do
        nil -> headers
        to -> Map.put(headers, "location", to)
      end
    empty(headers: headers)
  end

  @doc "Constructs a text response with a custom status or updates an existing response's status."
  @spec status(integer(), String.t()) :: Response.t()
  @spec status(Response.t(), integer()) :: Response.t()
  def status(response_or_code, code_or_body \\ "")
  def status(%Response{} = resp, code) when is_integer(code), do: %{resp | status: code}
  def status(code, body) when is_integer(code), do: text(body, status: code)
  @doc "Sets a response header, converting its name to lowercase."
  @spec header(Response.t(), String.Chars.t(), String.Chars.t()) :: Response.t()
  def header(%Response{} = resp, key, value) do
    %{resp | headers: Map.put(resp.headers, String.downcase(to_string(key)), to_string(value))}
  end
  @doc "Constructs a Server-Sent Events (SSE) streaming response."
  @spec stream((%{event: String.t(), data: term()} | term() -> term())) :: Response.t()
  def stream(callback) when is_function(callback, 1) do
    %Response{
      status: 200,
      content_type: "text/event-stream",
      body: callback,
      headers: %{
        "cache-control" => "no-cache, no-transform",
        "connection" => "keep-alive"
      }
    }
  end
end
