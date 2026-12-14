defmodule NexWebsite.DemoRoutes do
  @moduledoc false

  # Reject missing lessons before the LiveView handshake starts.
  def init(opts), do: opts

  def call(%{path_info: [prefix, slug]} = conn, _) do
    if URI.decode(prefix) == "examples" and
         not Enum.any?(NexWebsite.ExamplesCatalog.all(), &(&1.slug == URI.decode(slug))) do
      conn |> Nex.Handler.Errors.send_error_page(404, "Page Not Found", nil) |> Plug.Conn.halt()
    else
      conn
    end
  end

  def call(conn, _), do: conn
end
