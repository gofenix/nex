defmodule Nex.HttpContractTest do
  use ExUnit.Case, async: false
  use Nex.Test

  import Plug.Conn, only: [get_resp_header: 2]

  defmodule Pages.Index do
    def render(_), do: "page"
    def save(_req), do: Nex.empty()
  end

  defmodule Api.Items.Id do
    def get(%{query: %{"id" => "error"}}), do: raise("test error")
    def get(req), do: Nex.json(%{query: req.query, path: req.path, method: req.method})
    def post(req), do: Nex.json(%{body: req.body, page: Nex.Store.get_page_id()})
  end

  defmodule Api.Explicit do
    def delete(_req), do: Nex.empty()
    def head(_), do: Nex.empty() |> Nex.header("x-verb", "head")
    def options(_), do: Nex.empty() |> Nex.header("x-verb", "options")
  end

  defmodule Rewrite do
    def init(opts), do: opts

    def call(conn, _) do
      id = if conn.request_path == "/failed", do: "error", else: "new"
      %{conn | method: "GET", path_info: ["api", "items", id], request_path: "/api/items/" <> id}
    end
  end

  @moduletag :tmp_dir
  setup %{tmp_dir: src} do
    keys = [:src_path, :app_module, :plugs]
    original = Keyword.take(Application.get_all_env(:nex_core), keys)

    for file <- ["pages/index.ex", "api/items/[id].ex", "api/explicit.ex"] do
      path = Path.join(src, file)
      File.mkdir_p!(Path.dirname(path))

      source =
        case file do
          "pages/index.ex" ->
            "defmodule Nex.HttpContractTest.Pages.Index do\n def save(_req), do: Nex.empty()\nend"

          "api/items/[id].ex" ->
            "defmodule Nex.HttpContractTest.Api.Items.Id do\n def get(req), do: req\n def post(req), do: req\nend"

          "api/explicit.ex" ->
            "defmodule Nex.HttpContractTest.Api.Explicit do\n def head(req), do: req\n def options(req), do: req\nend"
        end

      File.write!(path, source)
    end

    Nex.Config.configure(src_path: src, app_module: __MODULE__, plugs: [])

    on_exit(fn ->
      for key <- keys, do: Application.delete_env(:nex_core, key)
      Nex.Config.configure(original)
      Nex.RouteDiscovery.clear_cache()
    end)
  end

  test "a compiled verb absent from the route declaration is not callable" do
    conn = delete("/api/explicit") |> assert_status(405)
    refute String.contains?(hd(get_resp_header(conn, "allow")), "DELETE")
  end

  test "rewrites select both the new path and verb" do
    Nex.Config.configure(plugs: [Rewrite])
    assert %{"method" => "GET", "query" => %{"id" => "new"}} = post("/alias") |> assert_json()

    assert %{"error" => "Internal Server Error"} =
             post("/failed") |> assert_status(500) |> assert_json()
  end

  test "dynamic segments decode once, repeated query values retain wire order, path wins" do
    path = "/api/items/caf%C3%A9%2F%2520+"

    req =
      get(path <> "?id=1&id=2&tag=a+b&tag=c&filter[x]=y&color[]=red&color[]=blue")
      |> assert_json()

    assert req["path"] == path

    assert req["query"] == %{
             "id" => "café/%20+",
             "tag" => ["a b", "c"],
             "filter" => %{"x" => "y"},
             "color" => ["red", "blue"]
           }

    for invalid <- ["%", "%x1", "%FF"], do: assert_status(get("/api/items/" <> invalid), 400)
  end

  test "HEAD falls back to GET without a response body and explicit handlers win" do
    for path <- ["/", "/api/items/1"] do
      assert %{status: 200, resp_body: ""} = head(path)
    end

    assert get_resp_header(head("/api/explicit"), "x-verb") == ["head"]
    assert get_resp_header(options("/api/explicit"), "x-verb") == ["options"]
  end

  test "OPTIONS and unsupported methods return matching Allow headers" do
    for {path, verbs} <- [
          {"/", ~w(GET HEAD OPTIONS)},
          {"/api/items/1", ~w(GET POST HEAD OPTIONS)},
          {"/save", ~w(POST PUT PATCH DELETE OPTIONS)}
        ] do
      conn = options(path) |> assert_status(204)
      assert get_resp_header(conn, "allow") == [Enum.join(verbs, ", ")]
      unknown = Plug.Test.conn("PURGE", path) |> Nex.Router.call([]) |> assert_status(405)
      assert get_resp_header(unknown, "allow") == get_resp_header(conn, "allow")
    end

    assert get_resp_header(get("/save") |> assert_status(405), "allow") == [
             "POST, PUT, PATCH, DELETE, OPTIONS"
           ]

    assert get_resp_header(post("/") |> assert_status(405), "allow") == ["GET, HEAD, OPTIONS"]
    assert_status(options("/missing"), 404)
    assert_status(options("/api/missing/resource"), 404)

    assert get_resp_header(delete("/api/items/1") |> assert_status(405), "allow") == [
             "GET, POST, HEAD, OPTIONS"
           ]
  end

  test "Nex.Test routes raw JSON, form and multipart bodies through Plug.Parsers" do
    headers = [{"content-type", "application/json"}]

    assert %{"body" => %{"n" => 2}} =
             post("/api/items/1", ~s({"n":2}), headers: headers) |> assert_json()

    assert_status(post("/api/items/1", "{", headers: headers), 400)
    headers = [{"content-type", "application/x-www-form-urlencoded"}]

    assert %{"page" => "view", "body" => %{"name" => "two words"}} =
             post("/api/items/1", "name=two+words&_nex_page_id=view", headers: headers)
             |> assert_json()

    headers = [{"content-type", "multipart/form-data; boundary=parts"}]
    body = "--parts\r\nContent-Disposition: form-data; name=\"name\"\r\n\r\nNex\r\n--parts--\r\n"

    assert %{"body" => %{"name" => "Nex"}} =
             post("/api/items/1", body, headers: headers) |> assert_json()
  end

  test "concurrent updates recompute the callback after a conflicting write" do
    page = Nex.Store.generate_page_id()
    Nex.Store.set_page_id(page)
    Nex.Store.put(:count, 0)
    parent = self()

    task =
      Task.async(fn ->
        Nex.Store.set_page_id(page)

        Nex.Store.update(:count, 0, fn value ->
          if value == 0 do
            send(parent, :read)

            receive do
              :continue -> :ok
            end
          end

          value + 1
        end)
      end)

    assert_receive :read, 1000
    Nex.Store.put(:count, 1)
    send(task.pid, :continue)
    assert Task.await(task) == 2
    assert Nex.Store.get(:count) == 2
  end
end
