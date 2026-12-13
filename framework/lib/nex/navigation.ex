defmodule Nex.Navigation do
  @moduledoc false
  import Phoenix.Component, only: [sigil_H: 2, render_slot: 1]

  def link(%{href: href} = assigns) do
    {prefetch, assigns} = Map.pop(assigns, :prefetch, false)
    local = String.starts_with?(href, "/") and not String.starts_with?(href, "//")
    rest = Map.drop(assigns, [:href, :inner_block, :__changed__, :__given__, :__slot__])
    {warm, assets} = hints(prefetch, href, local)
    assigns = Map.merge(assigns, %{rest: rest, local: local, warm: warm, assets: assets})

    ~H"""
    {Enum.map(@assets, &preload/1)}
    <a href={@href} hx-boost={if @local, do: "true", else: "false"} data-nex-prefetch={@warm} {@rest}>{render_slot(@inner_block)}</a>
    """
  end

  defp preload({src, type}) do
    {:safe, attrs} = Phoenix.HTML.attributes_escape(rel: "preload", as: type, href: src)
    {:safe, ["<link", attrs, ">"]}
  end

  defp hints(true, href, true) do
    with %URI{path: path, query: nil, fragment: nil} <- URI.parse(href),
         false <- String.contains?(path, ["\\", "%", ".."]),
         parts <-
           String.split(path, "/", trim: true),
         false <- List.first(parts) in ["api", "ws", "nex", "static"],
         {:ok, module, _} <- Nex.RouteDiscovery.resolve(:pages, parts),
         true <- Nex.Static.mode(module) != :ssr do
      {"true", []}
    else
      _ -> {nil, []}
    end
  end

  defp hints(files, _, true) when is_list(files) do
    assets =
      for "/static/" <> _ = src <- Enum.uniq(files),
          not String.contains?(src, ["\\", "..", "%", "?", "#"]),
          type = asset_type(Path.extname(src)),
          type != nil,
          do: {src, type}

    {nil, assets}
  end

  defp hints(_, _, _), do: {nil, []}
  defp asset_type(ext) when ext in ~w(.png .gif .webp .jpg .jpeg .svg .avif), do: "image"
  defp asset_type(".js"), do: "script"
  defp asset_type(".css"), do: "style"
  defp asset_type(_), do: nil

  def script(page_id, csrf_token, reload) do
    """
    <script data-nex-page>
    (() => {
      document.body.dataset.pageId = "#{page_id}";
      document.body.dataset.csrfToken = "#{csrf_token}";
      if (window.__nexNavigation) return;
      window.__nexNavigation = true;
      document.body.addEventListener('htmx:configRequest', function(evt) {
        evt.detail.headers['X-Nex-Page-Id'] = document.body.dataset.pageId;
        evt.detail.headers['X-CSRF-Token'] = document.body.dataset.csrfToken;
      });

      const selector = 'meta[name]:not([name="viewport"]),meta[property],link[rel="canonical"]';
      const metadata = head => Array.from(head.querySelectorAll(selector), el => el.outerHTML).join('');
      let current = document.currentScript;
      current.dataset.head = metadata(document.head);
      function restore(html) {
        const marker = document.querySelector('script[data-nex-page]');
        if (!marker || marker === current) return;
        current = marker;
        const parser = new DOMParser();
        const source = parser.parseFromString(marker.dataset.head ?? html, 'text/html');
        marker.dataset.head = metadata(source.head);
        document.head.querySelectorAll(selector).forEach(el => el.remove());
        source.head.querySelectorAll(selector).forEach(el => document.head.append(el));
      }
      document.addEventListener('htmx:afterSwap', e => restore(e.detail.xhr?.responseText));
      document.addEventListener('htmx:historyRestore', e => restore(e.detail.serverResponse));
      const pending = new Set();
      function warm(event) {
        const anchor = event.target.closest?.('a[data-nex-prefetch]');
        if (!anchor || navigator.connection?.saveData || anchor.contains(event.relatedTarget)) return;
        if (event.type === 'focusin' && !anchor.matches(':focus-visible')) return;
        const url = new URL(anchor.href);
        if (url.origin !== location.origin || url.search || url.hash || pending.has(url.href)) return;
        pending.add(url.href);
        fetch(url, {credentials: 'omit', redirect: 'error', mode: 'same-origin', cache: 'no-store',
          headers: {'X-Nex-Prefetch': 'true'}})
          .catch(() => {})
          .finally(() => pending.delete(url.href));
      }
      document.addEventListener('pointerover', warm);
      document.addEventListener('focusin', warm);
      #{reload}
    })();
    </script>
    """
  end
end
