defmodule Nex.FlashLifecycleTest do
  use ExUnit.Case, async: false
  use Nex.Test

  defmodule Pages.Index do
    def mount(_req) do
      first = Nex.Flash.get(:notice)
      if callback = Process.get(:during_mount), do: callback.()
      %{first: first}
    end

    def render(assigns), do: "#{assigns.first}/#{Nex.Flash.get(:notice)}"

    def save(_req) do
      Nex.Flash.put(:notice, "saved")
      Nex.redirect("/hop")
    end
  end

  defmodule Pages.Concurrent do
    def mount(req) do
      # Both GETs must have captured their snapshots before either reads.
      send(Process.get(:observer), {:ready, self(), Nex.Session.session_id()})

      receive do
        :resume -> :ok
      after
        5000 -> raise "GET barrier timed out"
      end

      notice = if req.query["pop"], do: Nex.Flash.pop_all()[:notice], else: Nex.Flash.get(:notice)
      %{notice: notice || "empty"}
    end

    def render(assigns), do: {:safe, ["<p>", assigns.notice, "</p>"]}
  end

  defmodule Pages.Hop do
    def mount(_req), do: Nex.redirect("/")
  end

  defmodule Pages.Public do
    def render_mode, do: :static
    def render(_assigns), do: "public"
  end

  defmodule Pages.Silent do
    def render(_assigns), do: "silent"
  end

  defmodule Api.Fragment do
    def get(_req), do: Nex.html("snippet")
  end

  @moduletag :tmp_dir
  setup %{tmp_dir: src} do
    keys = [:src_path, :app_module, :priv_dir, :plugs, :state_node]
    original = Keyword.take(Application.get_all_env(:nex_core), keys)

    on_exit(fn ->
      for key <- keys, do: Application.delete_env(:nex_core, key)
      Nex.Config.configure(original)
      Nex.RouteDiscovery.clear_cache()
    end)

    for {file, module, handler} <- [
          {"pages/index.ex", Pages.Index, "save"},
          {"pages/concurrent.ex", Pages.Concurrent, "mount"},
          {"pages/hop.ex", Pages.Hop, "mount"},
          {"pages/public.ex", Pages.Public, "render"},
          {"pages/silent.ex", Pages.Silent, "render"},
          {"api/fragment.ex", Api.Fragment, "get"}
        ] do
      path = Path.join(src, file)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "defmodule #{inspect(module)} do\n def #{handler}(_req), do: :ok\nend")
    end

    File.mkdir_p!(Path.join(src, "static"))
    File.write!(Path.join(src, "static/file.html"), "asset")
    Nex.Config.configure(src_path: src, priv_dir: src, app_module: __MODULE__, plugs: [])
  end

  test "redirects and background requests preserve flash through the first dynamic GET" do
    saved = post("/save")
    assert saved.status in 300..399
    assert get("/hop", from: saved).status in 300..399
    assert get("/api/fragment", from: saved, headers: [{"x-nex-page-id", "id"}]).status == 200
    assert get("/static/file.html", from: saved).status == 200
    assert get("/public", from: saved).status == 200
    assert head("/", from: saved).status == 200
    assert get("/", from: saved, headers: [{"x-nex-prefetch", "true"}]).status == 204
    assert get("/", from: saved).resp_body =~ "saved/saved"
    refute get("/", from: saved).resp_body =~ "saved"
  end

  test "logout replaces the login cookie and carries a one-time flash without reviving the user" do
    login = Plug.Test.conn(:post, "/login") |> Nex.Handler.Lifecycle.prepare()
    Nex.Session.put(:user, "alice")
    login = Plug.Conn.send_resp(login, 204, "")

    logout =
      Plug.Test.conn(:post, "/logout")
      |> Plug.Test.recycle_cookies(login)
      |> Nex.Handler.Lifecycle.prepare()

    assert Nex.Session.get(:user) == "alice"
    Nex.Session.clear()
    Nex.Flash.put(:notice, "logged out")
    logout = Nex.Handler.Responder.send_response(logout, Nex.redirect("/"))

    assert logout.resp_cookies["_nex_session"].max_age > 0
    refute logout.resp_cookies["_nex_session"].value == login.resp_cookies["_nex_session"].value
    Process.put(:during_mount, fn -> refute Nex.Session.get(:user) end)
    assert get("/", from: logout).resp_body =~ "logged out/logged out"

    for previous <- [logout, login] do
      page = get("/", from: previous)
      assert page.status == 200
      refute page.resp_body =~ "logged out"
    end
  end

  test "the next dynamic page also consumes unread flash" do
    saved = post("/save")
    assert get("/silent", from: saved).status == 200
    refute get("/", from: saved).resp_body =~ "saved"
  end

  test "overlapping GETs can both render a snapshot but only one can pop the message" do
    observer = self()

    for {path, expected} <- [
          {"/concurrent", ["saved", "saved"]},
          {"/concurrent?pop=yes", ["empty", "saved"]}
        ] do
      saved = post("/save")
      assert saved.status in 300..399

      tasks =
        for _ <- 1..2 do
          Task.async(fn ->
            Process.put(:observer, observer)
            get(path, from: saved)
          end)
        end

      ids =
        for %{pid: pid} <- tasks do
          assert_receive {:ready, ^pid, id} when is_binary(id), 2000
          id
        end

      assert [id, id] = ids
      for task <- tasks, do: send(task.pid, :resume)

      rendered =
        for task <- tasks do
          assert %{status: 200, resp_body: body} = Task.await(task)
          [_, notice] = Regex.run(~r{<p>(saved|empty)</p>}, body)
          notice
        end

      assert Enum.sort(rendered) == expected
      assert %{status: 200, resp_body: body} = get("/", from: saved)
      refute body =~ "saved"
    end
  end

  test "a slow GET only consumes the versions it started with" do
    for {change, expected} <- [
          {fn -> Nex.Flash.put(:notice, "new") end, %{notice: "new"}},
          {fn -> Nex.Flash.put(:notice, "saved") end, %{notice: "saved"}},
          {fn -> Nex.Flash.put(:info, "other") end, %{info: "other"}},
          {fn ->
             Nex.Flash.clear()
             Nex.Flash.put(:notice, "saved")
           end, %{notice: "saved"}},
          {fn -> Nex.Flash.clear() end, %{}}
        ] do
      saved = post("/save")
      assert slow_get(saved, change).resp_body =~ "saved/saved"
      assert pending(saved) == expected
    end
  end

  test "an empty snapshot cannot consume a later write or create a session" do
    refute Map.has_key?(get("/").resp_cookies, "_nex_session")
    saved = post("/save")
    get("/", from: saved)
    refute slow_get(saved, fn -> Nex.Flash.put(:notice, "later") end).resp_body =~ "later"
    assert pending(saved) == %{notice: "later"}
  end

  test "an unavailable state node leaves public responses usable and renders a page error" do
    saved = post("/save")
    Nex.Config.configure(state_node: :"offline@127.0.0.1")
    assert get("/static/file.html", from: saved).status == 200
    assert get("/public", from: saved).status == 200
    assert get("/api/fragment", from: saved).status == 200
    ExUnit.CaptureLog.capture_log(fn -> assert get("/", from: saved).status == 500 end)
  end

  defp slow_get(saved, change) do
    parent = self()

    task =
      Task.async(fn ->
        Process.put(:during_mount, fn ->
          send(parent, :mounted)

          receive do
            :resume -> :ok
          end
        end)

        get("/", from: saved)
      end)

    assert_receive :mounted, 2000

    conn =
      Plug.Test.conn(:post, "/save")
      |> Plug.Test.recycle_cookies(saved)
      |> Nex.Handler.Lifecycle.prepare()

    change.()
    Nex.Handler.Responder.send_response(conn, Nex.redirect("/"))
    send(task.pid, :resume)
    Task.await(task)
  end

  defp pending(saved) do
    conn =
      Plug.Test.conn(:get, "/")
      |> Plug.Test.recycle_cookies(saved)
      |> Nex.Handler.Lifecycle.prepare()

    messages = Nex.Flash.pop_all()
    Plug.Conn.send_resp(conn, 204, "")
    messages
  end
end
