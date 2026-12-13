defmodule Nex.RouteDiscovery do
  @moduledoc "Discovers and matches dynamic routes from file system structure."
  @doc "HTTP methods supported by API routes."
  def api_methods, do: [:get, :post, :put, :patch, :delete, :head, :options]

  @doc "Page actions are public unary functions other than callbacks and compiler exports."
  def action?(name) when is_atom(name) do
    name not in [:mount, :render, :layout, :head, :module_info, :behaviour_info] and
      not String.starts_with?(Atom.to_string(name), ["__", "MACRO-"])
  end

  @doc "Discovers all routes from the given source directory. Returns a list of route definitions."
  def discover_routes(src_path, type \\ :pages) do
    base_path = Path.join(src_path, to_string(type))

    base_path
    |> discover_routes_recursive(base_path, [])
    |> Enum.sort_by(&{route_priority(&1), &1.file_path})
  end

  defp discover_routes_recursive(path, base, acc) do
    entries =
      case File.ls(path) do
        {:ok, names} -> names
        {:error, _} -> []
      end

    Enum.reduce(entries, acc, fn entry, acc ->
      full_path = Path.join(path, entry)

      cond do
        File.dir?(full_path) ->
          discover_routes_recursive(full_path, base, acc)

        String.ends_with?(entry, ".ex") and not reserved_file?(entry) ->
          [build_route(full_path, base) | acc]

        true ->
          acc
      end
    end)
  end

  defp build_route(file_path, base_path) do
    segments =
      file_path |> Path.relative_to(base_path) |> String.replace_suffix(".ex", "") |> Path.split()

    parts = Enum.map(segments, &parse_segment/1)
    pattern = if List.last(segments) == "index", do: Enum.drop(parts, -1), else: parts

    %{
      file_path: file_path,
      pattern: pattern,
      param_names: for({type, name} <- pattern, type != :static, do: name),
      module_parts: Enum.map(parts, fn {_, name} -> Macro.camelize(name) end),
      has_catchall:
        Enum.any?(pattern, fn {type, _} -> type in [:catchall, :optional_catchall] end),
      segment_count: length(pattern)
    }
  end

  @segments [
    {"[[...", "]]", :optional_catchall, 5..-3//1},
    {"[...", "]", :catchall, 4..-2//1},
    {"[", "]", :dynamic, 1..-2//1}
  ]
  defp parse_segment(segment) do
    Enum.find_value(@segments, {:static, segment}, fn {prefix, suffix, type, range} ->
      if String.starts_with?(segment, prefix) and String.ends_with?(segment, suffix),
        do: {type, String.slice(segment, range)}
    end)
  end

  @doc "Matches a URL path against discovered routes. Returns {:ok, module_name, params} or :error"
  def match_route(routes, url_path, app_module, prefix) do
    Enum.find_value(routes, :error, fn route ->
      with {:ok, params} <- match_pattern(route.pattern, url_path, %{}),
           do: {:ok, build_module_name(app_module, prefix, route.module_parts), params},
           else: (:error -> nil)
    end)
  end

  defp match_pattern([], [], params), do: {:ok, params}

  defp match_pattern([{type, name}], remaining, params)
       when not is_map_key(params, name) and
              (type == :optional_catchall or (type == :catchall and remaining != [])),
       do: {:ok, Map.put(params, name, remaining)}

  defp match_pattern([{:dynamic, name} | pattern], [segment | path], params)
       when not is_map_key(params, name),
       do: match_pattern(pattern, path, Map.put(params, name, segment))

  defp match_pattern([{:static, value} | pattern], [segment | path], params)
       when value == segment,
       do: match_pattern(pattern, path, params)

  defp match_pattern(_pattern, _path, _params), do: :error
  defp build_module_name(app, prefix, parts), do: Enum.join([app, prefix | parts], ".")

  # Static segments outrank dynamic segments, then catch-alls and optional catch-alls.
  @priority %{static: 0, dynamic: 1, catchall: 2, optional_catchall: 3}
  defp route_priority(route),
    do:
      {Enum.map(route.pattern, fn {type, _} -> Map.fetch!(@priority, type) end),
       -route.segment_count}

  @doc "Gets or initializes the discovered route definitions for an application."
  def get_routes(src_path, type) do
    app = Nex.Config.app_module()
    key = {:nex_routes_discovered, src_path, app, type}
    :persistent_term.get(key, nil) || cache(key, load_routes(src_path, app, type))
  end

  defp load_routes(src_path, app, type) do
    if Nex.Config.dev?() or File.dir?(src_path),
      do: discover_routes(src_path, type),
      else: Nex.RouteManifest.routes(app, type) || []
  end

  @doc "Clears the route and layout caches. Called when files change during development."
  def clear_cache do
    for {key, _} <- :persistent_term.get(), route_cache_key?(key), do: :persistent_term.erase(key)
    table = :ets.whereis(:nex_route_cache)
    if table != :undefined, do: :ets.delete_all_objects(table)
    :ok
  end

  defp route_cache_key?({:nex_routes_compiled, _, _, _}), do: true
  defp route_cache_key?({:nex_routes_discovered, _, _, _}), do: true
  defp route_cache_key?({type, _}), do: type in [:nex_routes_module, :nex_layout_cache]
  defp route_cache_key?(_), do: false
  @doc "Unified route resolution entry point."
  def resolve(type, path)

  def resolve(type, path) when type in [:pages, :api] do
    app_module = Nex.Config.app_module()
    src_path = Nex.Config.src_path()
    key = {:nex_routes_compiled, src_path, app_module, type}

    {static_map, dynamic_list} =
      :persistent_term.get(key, nil) || compile_routes(key, src_path, app_module, type)

    case static_map do
      %{^path => module} -> resolved_route(module, %{})
      _ -> resolve_dynamic(dynamic_list, path)
    end
  end

  def resolve(:action, []), do: resolve(:action, ["index"])

  def resolve(:action, [action]) do
    with {module, %{^action => atom}} <- index_actions(),
         true <- function_exported?(module, atom, 1),
         do: {:ok, module, action, %{}},
         else: (_ -> :error)
  end

  def resolve(:action, segments) do
    [action | path] = Enum.reverse(segments)

    with {:ok, module, params} <- resolve(:pages, :lists.reverse(path)),
         {:ok, atom} <- Nex.Utils.safe_to_existing_atom(action),
         true <- action?(atom) and function_exported?(module, atom, 1),
         do: {:ok, module, action, params},
         else: (_ -> :error)
  end

  defp compile_routes(key, src_path, app_module, type) do
    prefix = if type == :pages, do: "Pages", else: "Api"

    {static, dynamic_rev} =
      Enum.reduce(get_routes(src_path, type), {%{}, []}, fn route, {static, dynamic} ->
        name = build_module_name(app_module, prefix, route.module_parts)

        module =
          case Nex.Utils.safe_to_existing_module(name) do
            {:ok, module} -> module
            :error -> {:unresolved, name}
          end

        if route.param_names == [] do
          path = Enum.map(route.pattern, fn {:static, segment} -> segment end)
          {Map.put_new(static, path, module), dynamic}
        else
          {static, [{route.pattern, module} | dynamic]}
        end
      end)

    cache(key, {static, Enum.reverse(dynamic_rev)})
  end

  defp resolve_dynamic([], _path), do: :error

  defp resolve_dynamic([{pattern, module} | rest], path) do
    case match_pattern(pattern, path, %{}) do
      {:ok, params} -> resolved_route(module, params)
      :error -> resolve_dynamic(rest, path)
    end
  end

  defp resolved_route({:unresolved, name}, params) do
    key = {:nex_routes_module, name}

    if module = :persistent_term.get(key, nil) do
      {:ok, module, params}
    else
      with {:ok, module} <- Nex.Utils.safe_to_existing_module(name),
           do: {:ok, cache(key, module), params}
    end
  end

  defp resolved_route(module, params), do: {:ok, module, params}

  defp index_actions do
    app = Nex.Config.app_module()
    key = {:nex_routes_compiled, Nex.Config.src_path(), app, :index_action}
    :persistent_term.get(key, nil) || compile_index(key, app)
  end

  defp compile_index(key, app) do
    with {:ok, module, %{}} <- resolve(:pages, []),
         true <- Atom.to_string(module) == "Elixir.#{app}.Pages.Index" do
      actions =
        Map.new(
          for {name, 1} <- module.module_info(:exports),
              action?(name),
              do: {Atom.to_string(name), name}
        )

      cache(key, {module, actions})
    end
  end

  defp cache(key, value) do
    :persistent_term.put(key, value)
    value
  end

  @doc false
  def reserved_file?(name), do: String.starts_with?(name, "_") or name in ["404.ex", "500.ex"]
end
