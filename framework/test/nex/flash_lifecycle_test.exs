defmodule Nex.FlashLifecycleTest do
  use ExUnit.Case, async: false
  use Nex.Test

  defmodule Pages.Index do
    def mount(_req), do: %{first: Nex.Flash.get(:notice)}
    def render(assigns), do: "#{assigns.first}/#{Nex.Flash.get(:notice)}"

    def save(_req) do
      Nex.Flash.put(:notice, "saved")
      Nex.redirect("/hop")
    end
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
    keys = [:src_path, :app_module, :priv_dir, :plugs]
    original = Keyword.take(Application.get_all_env(:nex_core), keys)

    on_exit(fn ->
      for key <- keys, do: Application.delete_env(:nex_core, key)
      Nex.Config.configure(original)
      Nex.RouteDiscovery.clear_cache()
    end)

    for {file, module, handler} <- [
          {"pages/index.ex", Pages.Index, "save"},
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
    assert hx_get("/hop", from: saved).status == 200
    assert get("/api/fragment", from: saved, headers: [{"x-nex-page-id", "id"}]).status == 200
    assert get("/static/file.html", from: saved).status == 200
    assert get("/public", from: saved).status == 200
    assert head("/", from: saved).status == 200
    assert get("/", from: saved, headers: [{"x-nex-prefetch", "true"}]).status == 204
    assert hx_get("/", from: saved).resp_body =~ "saved/saved"
    refute get("/", from: saved).resp_body =~ "saved"
  end

  test "the next dynamic page also consumes unread flash" do
    saved = post("/save")
    assert get("/silent", from: saved).status == 200
    refute get("/", from: saved).resp_body =~ "saved"
  end
end
