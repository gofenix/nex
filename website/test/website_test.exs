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
        get(path) |> assert_status(200) |> assert_html("/static/site.css")
      end
    end)
  end

  test "documentation only resolves a single document slug" do
    get("/docs/%69ntro") |> assert_status(200)

    for path <- ["/docs/unknown", "/docs/a/b", "/docs/a%2Fb", "/docs/intro.md", "/docs/%00"] do
      get(path) |> assert_status(404)
    end
  end

  test "landing pages display the interactive examples" do
    for path <- ["/", "/features", "/getting_started"] do
      get(path) |> assert_status(200) |> assert_html("use Nex.Page") |> assert_html("phx-click")
    end

    get("/features") |> assert_html("phx-change") |> assert_html("phx-submit")
  end

  test "installation guides use the Git generator and the generated starter" do
    install =
      "mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer"

    for path <- ["/getting_started", "/docs/getting_started", "/docs/cli"] do
      conn = get(path) |> assert_status(200)
      assert_html(conn, install <> "\nmix nex.new my_app\ncd my_app")
      assert_html(conn, "mix nex.dev")
      assert_html(conn, "mix.lock")
      refute conn.resp_body =~ "mix archive.install hex nex_new"
    end

    get("/getting_started")
    |> assert_html("Increment")
    |> assert_html("Reset")
    |> assert_html("MyApp.Pages.Hello")

    get("/docs/cli") |> assert_html("--starter saas") |> assert_html("--local")
  end

  test "the home page links to all six lessons in order and a separate showcase" do
    conn = get("/") |> assert_status(200) |> assert_html("Learn Nex by building")
    root = "https://github.com/gofenix/nex/tree/main/"

    links = Regex.scan(~r|href="([^"]+/examples/[^"]+)"|, conn.resp_body, capture: :all_but_first)

    assert List.flatten(links) ==
             for(
               slug <- ~w(counter todos blog notes chat dashboard),
               do: root <> "examples/" <> slug
             )

    assert length(Regex.scan(~r/View source/, conn.resp_body)) == 6

    assert Regex.scan(~r|href="/examples/([^"]+)"|, conn.resp_body, capture: :all_but_first)
           |> List.flatten() == ~w(counter todos blog notes chat dashboard)

    assert_html(conn, root <> "showcase/bestof_ex")
  end

  test "every guide renders and its local documentation links resolve" do
    docs = Application.app_dir(:nex_website, "priv/docs")
    slugs = for file <- Path.wildcard(Path.join(docs, "*.md")), do: Path.basename(file, ".md")

    for slug <- slugs do
      conn = get("/docs/#{slug}") |> assert_status(200)

      for [_, linked] <- Regex.scan(~r|href="/docs/([^"#?]+)|, conn.resp_body) do
        assert linked in slugs, "#{slug} links to missing guide #{linked}"
      end
    end
  end

  test "published LiveView examples compile and dispatch their template events" do
    for file <- ["index_page.md", "hello_page.md", "live_form.md"] do
      {source, "elixir"} = NexWebsite.CodeExamples.get(file)
      [{page, _}] = Code.compile_string(source, file)
      {:ok, socket} = page.mount(%{}, %{}, %Phoenix.LiveView.Socket{})

      if file == "live_form.md" do
        params = %{"title" => " Read "}
        {:noreply, socket} = page.handle_event("preview", params, socket)
        assert socket.assigns.draft == " Read "
        assert socket.assigns.todos == []
        {:noreply, socket} = page.handle_event("add_todo", params, socket)
        assert socket.assigns.todos == ["Read"]
        assert socket.assigns.draft == ""
      else
        {:noreply, socket} = page.handle_event("increment", %{}, socket)
        assert socket.assigns.count == 1
      end
    end
  end
end
