defmodule NexWebsite.Pages.Docs.Path do
  use Nex

  def mount(req) do
    case Map.get(req.query, "path", []) do
      [] -> document("intro")
      [slug] -> document(slug)
      _ -> Nex.status(404)
    end
  end

  defp document(slug) do
    with true <- Regex.match?(~r/\A[a-z0-9_]+\z/, slug),
         {:ok, content, title} <- load_doc(slug) do
      %{
        title: "#{title} - Nex Documentation",
        doc_content: content,
        current_slug: slug,
        sidebar: get_sidebar()
      }
    else
      _ -> Nex.status(404)
    end
  end

  def render(assigns) do
    ~H"""
    <div class="wrap docs-layout">
      <aside class="docs-sidebar">
        <.contents groups={@sidebar} slug={@current_slug} />
      </aside>
      <details class="docs-menu">
        <summary>Browse documentation</summary>
        <.contents groups={@sidebar} slug={@current_slug} />
      </details>
      <article class="docs-prose">
        {raw(@doc_content)}
      </article>
    </div>
    """
  end

  defp contents(assigns) do
    ~H"""
    <nav aria-label="Documentation" class="docs-links">
      <section :for={{group, entries} <- @groups}>
        <h2>{group}</h2>
        <a :for={{label, path} <- entries}
           href={if String.starts_with?(path, "/"), do: path, else: "/docs/" <> path}
           aria-current={if @slug == path, do: "page"}>
          {label}
        </a>
      </section>
    </nav>
    """
  end

  defp load_doc(slug) do
    filename = slug <> ".md"
    path = Application.app_dir(:nex_website, ["priv", "docs", filename])

    with {:ok, markdown} <- File.read(path) do
      html = Earmark.as_html!(markdown, code_class_prefix: "language-")
      title = extract_title(markdown) || slug
      {:ok, html, title}
    end
  end

  defp extract_title(markdown) do
    case Regex.run(~r/^#\s+(.+)$/m, markdown) do
      [_, title] -> String.trim(title)
      _ -> nil
    end
  end

  defp get_sidebar do
    [
      {"Getting Started",
       [
         {"Introduction", "intro"},
         {"Installation", "getting_started"},
         {"Your first page", "tutorial_01_first_page"},
         {"Learning path", "learning_path"}
       ]},
      {"Core Concepts",
       [
         {"Pages and routing", "tutorial_05_routing"},
         {"Rendering", "core_render_guide"},
         {"LiveView pages", "core_liveview_guide"},
         {"State lifetime", "tutorial_04_state"},
         {"Events", "tutorial_02_events"},
         {"Forms", "tutorial_03_forms"},
         {"Components and layouts", "adv_component_guide"},
         {"Navigation", "navigation"}
       ]},
      {"Building Applications",
       [
         {"HTTP APIs", "adv_api_guide"},
         {"Database", "database_guide"},
         {"Authentication", "authentication"},
         {"Sessions and flash", "core_state_guide"},
         {"HTTP forms", "core_action_guide"},
         {"Validation", "core_validation_guide"},
         {"File uploads", "core_upload_guide"},
         {"Real-time updates", "realtime"},
         {"Server-sent events", "ext_sse_guide"},
         {"WebSockets and limits", "ext_websocket_rate_limit_guide"}
       ]},
      {"Production",
       [
         {"Deployment", "tutorial_06_deployment"},
         {"Environment", "core_env_guide"},
         {"Static rendering and caching", "static_rendering"},
         {"Scaling", "scaling"},
         {"Replicated state", "replicated_state"}
       ]},
      {"Examples",
       [
         {"Counter", "/examples/counter"},
         {"Todos", "/examples/todos"},
         {"Blog", "/examples/blog"},
         {"Notes", "/examples/notes"},
         {"Chat", "/examples/chat"},
         {"Dashboard", "/examples/dashboard"}
       ]},
      {"Reference",
       [
         {"CLI", "cli"},
         {"FAQ", "reference_faq"},
         {"Migration", "release_notes"},
         {"Architecture", "arch_overview"},
         {"AI-assisted development", "vibe_coding_guide"},
         {"All guides", "index"}
       ]}
    ]
  end
end
