defmodule Nex.ReloaderFilesTest do
  use ExUnit.Case, async: false

  alias Nex.{Reloader, RouteDiscovery}
  @moduletag :tmp_dir
  @layout ReloadFixture.Pages.App

  setup %{tmp_dir: root} do
    pages = Path.join(root, "pages")
    File.mkdir_p!(pages)
    previous = Application.get_all_env(:nex_core)
    Nex.Config.configure(src_path: root, app_module: "ReloadFixture")
    unless Process.whereis(Nex.PubSub), do: start_supervised!({Phoenix.PubSub, name: Nex.PubSub})
    Phoenix.PubSub.subscribe(Nex.PubSub, "live_reload")
    beam = Path.join(Mix.Project.compile_path(), "#{@layout}.beam")

    on_exit(fn ->
      File.rm(beam)
      :code.delete(@layout)
      :code.purge(@layout)
      RouteDiscovery.clear_cache()

      for key <- [:app_module, :src_path] do
        if Keyword.has_key?(previous, key),
          do: Application.put_env(:nex_core, key, previous[key]),
          else: Application.delete_env(:nex_core, key)
      end
    end)

    %{pages: pages, beam: beam}
  end

  test "watches configured sources and updates cached routes on moves", %{
    pages: pages,
    tmp_dir: root
  } do
    assert root in Reloader.watch_dirs()
    old = Path.join(pages, "old.ex")
    new = Path.join(pages, "new.ex")
    File.write!(old, ":ok")
    assert [%{file_path: ^old}] = RouteDiscovery.get_routes(root, :pages)
    File.rename!(old, new)
    event(old, :moved_from)
    assert [%{file_path: ^new}] = RouteDiscovery.get_routes(root, :pages)
    event(new, :moved_to)
    File.rm!(new)
    event(new, :renamed)
    assert [] == RouteDiscovery.get_routes(root, :pages)
  end

  test "deleting a compiled layout cannot reload it from disk", %{pages: pages, beam: beam} do
    path = Path.join(pages, "_app.ex")

    File.write!(
      path,
      "defmodule ReloadFixture.Pages.App do\n def render(_), do: \"custom-layout\"\nend"
    )

    [{@layout, binary}] = Code.compile_file(path)
    File.write!(beam, binary)
    assert render() =~ "custom-layout"
    File.rm!(path)
    event(path, :removed)
    refute File.exists?(beam)
    refute Code.ensure_loaded?(@layout)
    assert render() =~ "original-body"

    File.write!(
      path,
      "defmodule ReloadFixture.Pages.App do\n def render(_), do: \"new-layout\"\nend"
    )

    event(path, :created)
    assert render() =~ "new-layout"
    File.rm!(path)
    event(path, :deleted)
    assert render() =~ "original-body"
  end

  defp render, do: Nex.Handler.Layout.page(__MODULE__, %{}, "original-body", fn -> "" end)

  defp event(path, flag) do
    assert {:noreply, %{last_reload: time}} =
             Reloader.handle_info({:file_event, self(), {path, [flag]}}, %{last_reload: 0})

    assert time > 0
    assert_received {:reload, ^path}
  end
end
