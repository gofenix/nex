defmodule Nex.RequestMismatchTest do
  use ExUnit.Case, async: false
  use Nex.Test
  import Plug.Conn, only: [get_resp_header: 2]

  @page """
  defmodule Nex.RequestMismatchTest.Pages.Index do
    def mount(%Nex.Req{query: %{"id" => id}}), do: %{id: id}
    def render(assigns), do: assigns.id
    def save(%Nex.Req{body: %{"name" => "inside"}}), do: only_ok(Process.get(:unused_value))
    def save(%Nex.Req{body: %{"name" => "again"}} = req), do: save(%{req | body: %{}})
    def save(%Nex.Req{body: %{"name" => name}}) when is_binary(name), do: Nex.text(name)
    defp only_ok(:ok), do: :ok
  end
  """

  @api """
  defmodule Nex.RequestMismatchTest.Api.Items do
    def get(%Nex.Req{query: %{"id" => id}}), do: Nex.json(%{id: id})
    def post(%Nex.Req{body: %{"name" => "inside"}}), do: only_ok(Process.get(:unused_value))
    def post(%Nex.Req{body: %{"name" => "again"}} = req), do: post(%{req | body: %{}})
    def post(%Nex.Req{body: %{"name" => name}}) when is_binary(name), do: Nex.json(%{name: name})
    defp only_ok(:ok), do: :ok
  end
  """

  setup_all do
    Code.compile_string(@page)
    Code.compile_string(@api)
    :ok
  end

  @moduletag :tmp_dir
  @moduletag capture_log: true
  setup %{tmp_dir: src} do
    keys = [:src_path, :app_module, :plugs, :env]
    original = Keyword.take(Application.get_all_env(:nex_core), keys)

    for {file, source} <- [{"pages/index.ex", @page}, {"api/items.ex", @api}] do
      path = Path.join(src, file)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, source)
    end

    Nex.Config.configure(src_path: src, app_module: __MODULE__, plugs: [], env: :prod)

    on_exit(fn ->
      for key <- keys, do: Application.delete_env(:nex_core, key)
      Nex.Config.configure(original)
      Nex.RouteDiscovery.clear_cache()
    end)
  end

  test "page actions reject missing body fields after CSRF validation" do
    assert_status(post("/save", %{}, csrf: false), 403)
    conn = post("/save", %{"unexpected" => "private-value"}) |> assert_status(400)
    assert ["text/html" <> _] = get_resp_header(conn, "content-type")
    assert conn.resp_body =~ "Bad Request"
    refute conn.resp_body =~ "private-value"
    assert %{status: 200, resp_body: "Ada"} = post("/save", %{"name" => "Ada"})
  end

  test "API handlers reject missing query and body fields as JSON" do
    for conn <- [get("/api/items"), post("/api/items", %{"other" => "private-value"})] do
      assert %{"error" => "Bad Request"} == conn |> assert_status(400) |> assert_json()
    end

    assert %{"id" => "1"} = get("/api/items?id=1") |> assert_json()
    assert %{"name" => "Ada"} = post("/api/items", %{"name" => "Ada"}) |> assert_json()
    assert_status(delete("/api/items"), 405)
  end

  test "a guard that rejects the request also yields a bad request" do
    assert_status(post("/save", %{"name" => ["Ada"]}), 400)
    assert_status(post("/api/items", %{"name" => ["Ada"]}), 400)
  end

  test "errors inside matched handlers remain server errors" do
    for name <- ["inside", "again"] do
      assert_status(post("/save", %{"name" => name}), 500)

      assert %{"error" => "Internal Server Error"} =
               post("/api/items", %{"name" => name}) |> assert_status(500) |> assert_json()
    end
  end

  test "development error pages still render for nested failures" do
    Nex.Config.configure(env: :dev)
    bad = post("/save", %{"private" => "not-rendered"}) |> assert_status(400)
    refute bad.resp_body =~ "not-rendered"
    failure = post("/save", %{"name" => "again"}) |> assert_status(500)
    assert failure.resp_body =~ "Pages.Index.save/1"
  end

  test "dynamic SSR mount rejects a missing query parameter" do
    assert_status(get("/"), 400)
    assert_status(get("/?id=1"), 200)
  end
end
