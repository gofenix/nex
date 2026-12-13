defmodule Nex.Handler.Layout do
  @moduledoc false

  def page(module, assigns, content, script) do
    app = Nex.Config.app_module()
    key = {:nex_layout_cache, app}
    {layout, document} = :persistent_term.get(key, nil) || cache_layouts(key, app)
    body = [wrap_app(layout_override(module, layout, :page), assigns, content, :page), script.()]
    html = wrap_document(document, assigns, body, :page)

    if function_exported?(module, :head, 1) do
      tags = module.head(assigns) |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()
      merge_head(html, tags)
    else
      html
    end
  end

  @head_elements ~r/<!--.*?-->|<script\b.*?<\/script>|<style\b.*?<\/style>|<title\b.*?<\/title>|<(?:meta|link)\b[^>]*>/is
  defp merge_head(html, tags) do
    Regex.replace(
      ~r/(<head\b[^>]*>)(.*?)(<\/head>)/is,
      html,
      fn _, opening, head, closing ->
        # Keep the last declaration so page metadata overrides document defaults.
        parts = Regex.split(@head_elements, head <> tags, include_captures: true)
        {content, _} = List.foldr(parts, {[], MapSet.new()}, &keep_head_element/2)
        [opening, content, closing]
      end, global: false)
  end

  defp keep_head_element(tag, {content, seen} = acc) do
    key =
      cond do
        Regex.match?(~r/^<title\b/i, tag) ->
          :title

        Regex.match?(~r/^<link\b[^>]*\srel\s*=\s*["']canonical["']/i, tag) ->
          :canonical

        Regex.match?(~r/^<meta\b/i, tag) ->
          Regex.run(~r/\s(name|property)\s*=\s*["']([^"']+)["']/i, String.downcase(tag),
            capture: :all_but_first
          )

        true ->
          nil
      end

    cond do
      is_nil(key) -> {[tag | content], seen}
      MapSet.member?(seen, key) -> acc
      true -> {[tag | content], MapSet.put(seen, key)}
    end
  end

  def error(module, assigns, content) do
    content = IO.iodata_to_binary(html_iodata(content))

    layout =
      case layout_override(module, nil, :error) do
        :none -> nil
        nil -> resolve(Nex.Config.app_module(), "App")
        layout -> layout
      end

    body = wrap_app(layout, assigns, content, :error)
    wrap_document(resolve(Nex.Config.app_module(), "Document"), assigns, body, :error)
  end

  defp layout_override(module, default, mode) do
    override = if function_exported?(module, :layout, 0), do: module.layout(), else: default

    case override do
      :none when mode == :page -> nil
      value when is_atom(value) -> value
      _ -> default
    end
  end

  defp cache_layouts(key, app) do
    layouts = {resolve(app, "App"), resolve(app, "Document")}
    :persistent_term.put(key, layouts)
    layouts
  end

  defp resolve(app, name) do
    with {:ok, module} <- Nex.Utils.safe_to_existing_module("#{app}.Pages.#{name}"),
         do: module,
         else: (:error -> nil)
  end

  defp wrap_app(module, assigns, content, mode) do
    if render?(module, mode), do: render(module, assigns, content), else: content
  end

  defp wrap_document(module, assigns, body, mode) do
    title = Map.get(assigns, :title, "Nex App")

    if render?(module, mode) do
      IO.iodata_to_binary(render(module, %{title: title}, body))
    else
      default_document(body, title)
    end
  end

  defp render(module, assigns, content) do
    assigns =
      assigns
      |> Map.put(:inner_content, IO.iodata_to_binary(content))
      |> Map.put_new(:title, "Nex App")

    html_iodata(module.render(assigns))
  end

  defp render?(module, :page), do: !!module and function_exported?(module, :render, 1)
  defp render?(module, :error), do: module != nil
  defp html_iodata(html) when is_binary(html), do: html
  defp html_iodata(html), do: Phoenix.HTML.Safe.to_iodata(html)
  @doc false
  def default_document(body, title, head_tags \\ "") do
    title = title |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

    head = """
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="UTF-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <title>#{title}</title>
      #{head_tags}</head>
      <body>
    """

    IO.iodata_to_binary([head, "    ", body, "\n  </body>\n</html>\n"])
  end
end
