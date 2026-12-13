defmodule Nex.NavigationTest do
  use ExUnit.Case, async: false
  use Nex

  defmodule Pages.Index do
    def render_mode, do: :static
  end

  defmodule Pages.Gallery do
    def render_mode, do: {:revalidate, 300}
  end

  defmodule Pages.Account do
    def mount(_), do: raise("must never run for a hint")
  end

  @moduletag :tmp_dir
  setup %{tmp_dir: src} do
    original = Keyword.take(Application.get_all_env(:nex_core), [:src_path, :app_module])

    on_exit(fn ->
      for key <- [:src_path, :app_module], do: Application.delete_env(:nex_core, key)
      Nex.Config.configure(original)
      Nex.RouteDiscovery.clear_cache()
    end)

    Nex.Config.configure(src_path: src, app_module: __MODULE__)
    File.mkdir_p!(Path.join(src, "pages"))

    for name <- ~w(index gallery account) do
      module = Module.concat([__MODULE__, Pages, Macro.camelize(name)])

      File.write!(
        Path.join([src, "pages", name <> ".ex"]),
        "defmodule #{inspect(module)} do\n def render(_), do: \"\"\nend"
      )
    end

    :ok
  end

  defp render(href, prefetch) do
    assigns = %{href: href, prefetch: prefetch}

    ~H"""
    <.link href={@href} class="nav" prefetch={@prefetch}>Visit</.link>
    """
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  test "native links boost only local paths and do not prefetch by default" do
    html = render("/account", false)
    assert html =~ ~s(href="/account")
    assert html =~ ~s(class="nav")
    assert html =~ ~s(hx-boost="true")
    assert html =~ ">Visit</a>"
    refute html =~ "prefetch"
    assert render("https://example.org", true) =~ ~s(hx-boost="false")
  end

  test "only public static and ISR pages get a page warmup hint" do
    for path <- ["/", "/gallery"] do
      assert render(path, true) =~ ~s(data-nex-prefetch="true")
    end

    for path <- ["/account", "/missing", "/api/hello", "/gallery?view=1", "//example.org/gallery"] do
      refute render(path, true) =~ "data-nex-prefetch"
    end
  end

  test "preloads only explicit local assets with known types" do
    html =
      render("/gallery", [
        "/static/hero.svg",
        "/static/hero.svg",
        "/static/../api/a.png",
        "/api/a.png",
        "/static/data.json"
      ])

    assert html =~ ~s(rel="preload" as="image" href="/static/hero.svg")
    assert length(Regex.scan(~r/<link /, html)) == 1
  end
end
