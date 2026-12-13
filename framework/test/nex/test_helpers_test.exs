defmodule Nex.TestHelpers.Pages.Index do
  def mount(_req) do
    Nex.Session.put(:user, "Nex")
    Nex.Store.put(:message, "page state")
    Nex.Cookie.put("theme", "dark")
    %{}
  end

  def render(_assigns), do: "<p>Welcome to Nex</p>"

  def save(req) do
    Nex.json(%{
      name: req.body["name"],
      query_name: req.query["name"],
      header: req.headers["x-example"],
      user: Nex.Session.get(:user),
      theme: req.cookies["theme"],
      page: Nex.Store.get(:message)
    })
  end

  def remove(_req), do: Nex.empty() |> Nex.HTMX.retarget("#items")
  def go(_req), do: Nex.redirect("/next")
end

defmodule Nex.TestHelpers.Api.Items do
  def post(req), do: Nex.json(%{csrf: req.headers["x-csrf-token"], body: req.body})
end

defmodule Nex.TestHelpersTest do
  use ExUnit.Case, async: false
  use Nex.Test

  setup do
    original = Keyword.take(Application.get_all_env(:nex_core), [:src_path, :app_module])
    secret = System.get_env("SECRET_KEY_BASE")
    System.put_env("SECRET_KEY_BASE", String.duplicate("test", 16))
    src = Path.join(System.tmp_dir!(), "nex-test-helpers-#{System.unique_integer([:positive])}")

    for file <- ["pages/index.ex", "api/items.ex"] do
      path = Path.join(src, file)
      File.mkdir_p!(Path.dirname(path))
      File.cp!(__ENV__.file, path)
    end

    Nex.Config.configure(src_path: src, app_module: Nex.TestHelpers)

    on_exit(fn ->
      File.rm_rf!(src)
      Nex.RouteDiscovery.clear_cache()

      if secret,
        do: System.put_env("SECRET_KEY_BASE", secret),
        else: System.delete_env("SECRET_KEY_BASE")

      for key <- [:src_path, :app_module], do: Application.delete_env(:nex_core, key)
      for {key, value} <- original, do: Application.put_env(:nex_core, key, value)
    end)
  end

  test "carries cookies and page state from a full page across multiple writes" do
    initial = get("/") |> assert_status(200) |> assert_html("Welcome to Nex")
    assert_html(initial, ~r/dataset\.pageId = "[A-Za-z0-9_-]+"/)
    assert Map.has_key?(initial.resp_cookies, "_nex_session")

    saved =
      hx_post("/save?name=query", %{name: "body"}, from: initial, headers: [{"X-Example", "yes"}])
      |> assert_status(200)

    assert assert_json(saved) == %{
             "name" => "body",
             "query_name" => "query",
             "header" => "yes",
             "user" => "Nex",
             "theme" => "dark",
             "page" => "page state"
           }

    next = hx_post("/save", %{}, from: saved, cookies: %{"theme" => "light"})
    assert %{"user" => "Nex", "page" => "page state", "theme" => "light"} = assert_json(next)
  end

  test "sends HTTP and HTMX write requests with the appropriate CSRF defaults" do
    post("/save", %{name: "example"}) |> assert_status(200)
    hx_delete("/remove") |> assert_status(200) |> assert_hx_header("HX-Retarget", "#items")

    assert %{"csrf" => nil, "body" => %{"name" => "API"}} =
             post("/api/items", %{name: "API"}) |> assert_status(200) |> assert_json()
  end

  test "supports missing and invalid CSRF tokens" do
    hx_post("/save", %{}, csrf: false) |> assert_status(403)
    post("/save", %{}, csrf: "bad-token") |> assert_status(403)
  end

  test "asserts standard and HTMX redirects" do
    post("/go") |> assert_redirect("/next") |> assert_status(302)
    hx_post("/go") |> assert_redirect("/next") |> assert_hx_header("hx-redirect", "/next")
    hx_post("/go", %{}, headers: [{"hx-request", "false"}]) |> assert_redirect("/next")
  end
end
