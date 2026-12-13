defmodule NexWebsite.WebsiteTest do
  use ExUnit.Case, async: false
  use Nex.Test

  @src Path.expand("../src", __DIR__)

  test "pages and the document load bundled resources outside the project directory" do
    previous = Application.fetch_env(:nex_core, :src_path)
    Nex.Config.configure(src_path: @src)

    on_exit(fn ->
      case previous do
        {:ok, src} -> Nex.Config.configure(src_path: src)
        :error -> Application.delete_env(:nex_core, :src_path)
      end
    end)

    File.cd!(System.tmp_dir!(), fn ->
      for path <- ["/", "/features", "/getting_started", "/docs", "/docs/intro"] do
        get(path) |> assert_status(200) |> assert_html(~s(data-theme="cupcake"))
      end
    end)
  end

  test "documentation only resolves a single document slug" do
    get("/docs/%69ntro") |> assert_status(200)

    for path <- ["/docs/unknown", "/docs/a/b", "/docs/a%2Fb", "/docs/intro.md", "/docs/%00"] do
      get(path) |> assert_status(404)
    end
  end
end
