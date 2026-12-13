defmodule Nex.Navigation do
  @moduledoc false
  import Phoenix.Component, only: [sigil_H: 2, render_slot: 1]

  def link(%{href: href} = assigns) do
    {prefetch, assigns} = Map.pop(assigns, :prefetch, false)
    local = String.starts_with?(href, "/") and not String.starts_with?(href, "//")
    rest = Map.drop(assigns, [:href, :inner_block, :__changed__, :__given__, :__slot__])
    {warm, assets} = hints(prefetch, href, local)
    assigns = Map.merge(assigns, %{rest: rest, warm: warm, assets: assets})

    ~H"""
    {Enum.map(@assets, &preload/1)}
    <a href={@href} data-nex-prefetch={@warm} {@rest}>{render_slot(@inner_block)}</a>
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
