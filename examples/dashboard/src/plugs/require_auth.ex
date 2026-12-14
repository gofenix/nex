defmodule Dashboard.Plugs.RequireAuth do
  import Plug.Conn

  @public_prefixes [["login"], ["signup"], ["static"], ["nex"], ["api", "health"]]

  def init(opts), do: opts

  def call(conn, _opts) do
    path = conn.path_info

    public? =
      conn.request_path == "/favicon.ico" or
        path in [[], ["api", "signup"], ["api", "login"]] or
        Enum.any?(@public_prefixes, &List.starts_with?(path, &1))

    cond do
      public? or Dashboard.Accounts.current_user() != nil ->
        conn

      path == ["api", "projects"] ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(401, ~s({"error":"Sign in required."}))
        |> halt()

      true ->
        Nex.Flash.put(:error, "Please sign in to continue.")
        conn |> put_resp_header("location", "/login") |> send_resp(302, "") |> halt()
    end
  end
end
