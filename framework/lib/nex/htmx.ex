defmodule Nex.HTMX do
  @moduledoc "Helpers for inspecting HTMX requests and generating HTMX responses."

  alias Nex.{Req, Response}
  @doc ~s(Returns whether `HX-Request` is a non-empty string other than `"false"`.)
  @spec request?(Req.t() | Plug.Conn.t()) :: boolean()
  def request?(%Req{} = req), do: active?(req.headers["hx-request"])

  def request?(%Plug.Conn{} = conn),
    do: active?(List.last(Plug.Conn.get_req_header(conn, "hx-request")))

  defp active?(value) do
    is_binary(value) and value != "" and value != "false"
  end

  @doc ~s(Returns whether `HX-Boosted` is `"true"`.)
  @spec boosted?(Req.t()) :: boolean()
  def boosted?(%Req{} = req), do: req.headers["hx-boosted"] == "true"

  for {name, header} <- [
        target: "hx-target",
        trigger_name: "hx-trigger-name",
        trigger_id: "hx-trigger",
        current_url: "hx-current-url"
      ] do
    @doc "Returns the `#{header}` header or `nil`."
    @spec unquote(name)(Req.t()) :: String.t() | nil
    def unquote(name)(%Req{headers: headers}), do: headers[unquote(header)]
  end

  @doc "Constructs an HTMX-aware redirect. See Nex.redirect/2."
  defdelegate redirect(url, opts \\ []), to: Nex
  @doc "Constructs an HTMX-aware refresh. See Nex.refresh/1."
  defdelegate refresh(opts \\ []), to: Nex

  for {name, header, description} <- [
        {:push_url, "hx-push-url", "Pushes a URL onto browser history."},
        {:replace_url, "hx-replace-url", "Replaces the current URL in browser history."},
        {:retarget, "hx-retarget", "Changes the target element."},
        {:reswap, "hx-reswap", "Changes the swap method."}
      ] do
    @doc description
    @spec unquote(name)(term(), String.t()) :: Response.t()
    def unquote(name)(html_or_resp, value),
      do: put_header(wrap(html_or_resp), unquote(header), value)
  end

  for {name, header, timing} <- [
        {:trigger, "hx-trigger", "when the response arrives"},
        {:trigger_after_swap, "hx-trigger-after-swap", "after the swap"},
        {:trigger_after_settle, "hx-trigger-after-settle", "after the settle step"}
      ] do
    @doc "Adds an event to trigger #{timing}, merging with existing events for that step."
    @spec unquote(name)(term(), String.t(), term()) :: Response.t()
    def unquote(name)(html_or_resp, event, detail \\ nil) do
      response = wrap(html_or_resp)
      value = if detail, do: %{event => detail}, else: event
      put_header(response, unquote(header), merge(response.headers[unquote(header)], value))
    end
  end

  defp wrap(%Response{} = response), do: response
  defp wrap(html), do: Nex.html(html)

  defp put_header(response, key, value),
    do: %{response | headers: Map.put(response.headers, key, value)}

  defp merge(nil, event) when is_binary(event), do: event
  defp merge(nil, details) when is_map(details), do: Jason.encode!(details)

  defp merge(existing, event) when is_binary(existing) and is_binary(event) do
    case decode_trigger(existing) do
      {:ok, map} -> Jason.encode!(Map.put(map, event, %{}))
      :plain -> "#{existing}, #{event}"
    end
  end

  defp merge(existing, details) when is_binary(existing) and is_map(details) do
    case decode_trigger(existing) do
      {:ok, map} -> Jason.encode!(Map.merge(map, details))
      :plain -> Jason.encode!(Map.put(details, existing, %{}))
    end
  end

  defp decode_trigger("{" <> _ = existing) do
    case Jason.decode(existing) do
      {:ok, _} = decoded -> decoded
      _ -> :plain
    end
  end

  defp decode_trigger(_), do: :plain
end
