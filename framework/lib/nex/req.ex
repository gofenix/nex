defmodule Nex.Req do
  @moduledoc "Request struct passed to page `mount/1` callbacks, page actions, and API handlers."

  @type method :: :get | :post | :put | :patch | :delete | :head | :options
  @type params :: %{optional(String.t()) => term()}
  @type headers :: %{optional(String.t()) => String.t()}
  @type cookies :: %{optional(String.t()) => String.t()}

  @type t :: %__MODULE__{
          query: params(),
          body: params() | %Plug.Upload{} | nil,
          headers: headers(),
          cookies: cookies(),
          method: String.t(),
          path: String.t(),
          private: map()
        }

  defstruct [:query, :body, :headers, :cookies, :method, :path, :private]
  @doc "Constructs a Nex.Req from a Plug.Conn."
  @spec from_plug_conn(Plug.Conn.t(), params()) :: t()
  def from_plug_conn(%Plug.Conn{} = conn, path_params \\ %{}) do
    query = query_params(conn)
    conn = fetch_cookies(conn)

    %__MODULE__{
      query: merge_query(query, path_params),
      body: body_params(conn.body_params, conn.method),
      headers: normalize_headers(conn.req_headers),
      cookies: conn.cookies,
      method: conn.method,
      path: conn.request_path,
      private: conn.private
    }
  end

  defp query_params(%Plug.Conn{query_params: %Plug.Conn.Unfetched{}} = conn)
       when conn.query_string == "" and is_map(conn.params), do: %{}

  defp query_params(conn) do
    query = Plug.Conn.fetch_query_params(conn).query_params

    # Plug owns bracket syntax. Restore repeated top-level scalars in wire order.
    if String.contains?(conn.query_string, "&") do
      conn.query_string
      |> URI.query_decoder()
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.reduce(query, fn
        {key, [_, _ | _] = values}, acc when is_binary(:erlang.map_get(key, query)) ->
          Map.put(acc, key, values)

        _, acc ->
          acc
      end)
    else
      query
    end
  end

  defp merge_query(query, params) when params == %{}, do: query
  defp merge_query(%{} = query, params) when map_size(query) == 0 and is_map(params), do: params
  defp merge_query(query, params), do: Map.merge(query, params)
  defp body_params(%Plug.Conn.Unfetched{}, _), do: nil

  defp body_params(params, method)
       when map_size(params) == 0 and method in ["GET", "HEAD", "OPTIONS", "DELETE"], do: nil

  defp body_params(params, _) when is_map(params), do: params
  defp body_params(_, _), do: nil

  defp fetch_cookies(%Plug.Conn{cookies: %Plug.Conn.Unfetched{}} = conn),
    do: Plug.Conn.fetch_cookies(conn)

  defp fetch_cookies(conn), do: conn
  defp normalize_headers([]), do: %{}

  defp normalize_headers(headers),
    do: Map.new(headers, fn {name, value} -> {header_name(name), value} end)

  for name <- ["cookie", "content-type", "x-csrf-token", "hx-request", "x-nex-page-id"] do
    defp header_name(unquote(name)), do: unquote(name)
  end

  defp header_name(name), do: String.downcase(name)
end
