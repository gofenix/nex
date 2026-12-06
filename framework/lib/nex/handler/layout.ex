defmodule Nex.Handler.Layout do
  @moduledoc false

  def page(module, assigns, content, script) do
    app = Nex.Config.app_module()
    key = {:nex_layout_cache, app}
    {layout, document} = :persistent_term.get(key, nil) || cache_layouts(key, app)
    body = [wrap_app(layout_override(module, layout, :page), assigns, content, :page), script.()]
    wrap_document(document, assigns, body, :page)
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
