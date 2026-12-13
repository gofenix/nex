defmodule Nex.Static do
  @moduledoc """
  Builds public HTML for pages declaring `render_mode/0` as `:static` or
  `{:revalidate, seconds}`. All other pages default to request-time rendering.
  """

  require Logger
  alias Nex.{Config, RouteManifest, RouteDiscovery}

  @table :nex_static_cache

  @doc "Returns the page's rendering strategy."
  def mode(module) do
    case if(function_exported?(module, :render_mode, 0), do: module.render_mode(), else: :ssr) do
      mode when mode in [:ssr, :static] -> mode
      {:revalidate, n} = mode when is_integer(n) and n > 0 -> mode
      other -> raise ArgumentError, "Invalid #{inspect(module)}.render_mode/0: #{inspect(other)}"
    end
  end

  defp manifest(app),
    do: Module.concat([Nex.Static.Generated, Nex.Utils.normalize_module_name(app)])

  @doc false
  def clean!(app) do
    name = manifest(app)
    path = Path.join(Mix.Project.compile_path(), "#{name}.beam")
    if File.exists?(path), do: File.rm!(path)
    :code.purge(name)
    :code.delete(name)
    :ok
  end

  @doc false
  def build!(app) do
    clean!(app)
    routes = RouteManifest.routes(app, :pages) || raise "Missing Nex route manifest"
    pages = Enum.reject(routes, &(mode(&1.module) == :ssr))

    entries =
      for route <- pages, params <- paths!(route), into: %{} do
        path = url!(route, params, routes, app)
        {{route.module, params}, generate!(route.module, params, path)}
      end

    if pages != [] do
      name = manifest(app)

      body =
        quote do
          @moduledoc false
          def lookup(key), do: Map.get(unquote(Macro.escape(entries)), key)
        end

      {:module, ^name, binary, _} = Module.create(name, body, file: "nex.build", line: 1)
      File.write!(Path.join(Mix.Project.compile_path(), "#{name}.beam"), binary)
    end

    map_size(entries)
  end

  defp paths!(%{param_names: []}), do: [%{}]

  defp paths!(%{module: module, param_names: names}) do
    unless function_exported?(module, :paths, 0),
      do: raise(ArgumentError, "#{inspect(module)} must define paths/0")

    paths = module.paths()

    unless is_list(paths) and
             Enum.all?(paths, &(is_map(&1) and Enum.sort(Map.keys(&1)) == Enum.sort(names))) and
             Enum.uniq(paths) == paths do
      raise ArgumentError,
            "#{inspect(module)}.paths/0 must return unique maps with keys #{inspect(names)}"
    end

    paths
  end

  defp url!(route, params, routes, app) do
    segments =
      Enum.flat_map(route.pattern, fn
        {:static, segment} ->
          [segment]

        {kind, key} ->
          value = Map.fetch!(params, key)
          values = if kind == :dynamic, do: [value], else: value

          unless is_list(values) and (values != [] or kind == :optional_catchall) and
                   Enum.all?(
                     values,
                     &(is_binary(&1) and &1 not in ["", ".", ".."] and String.valid?(&1))
                   ) do
            raise ArgumentError, "Invalid #{kind} path value for #{key}: #{inspect(value)}"
          end

          values
      end)

    expected = Nex.Utils.normalize_module_name(route.module)

    unless RouteDiscovery.match_route(
             routes,
             segments,
             Nex.Utils.normalize_module_name(app),
             "Pages"
           ) == {:ok, expected, params} do
      raise ArgumentError, "Static path #{inspect(segments)} is shadowed by another page"
    end

    "/" <>
      Enum.map_join(segments, "/", &URI.encode(&1, fn byte -> URI.char_unreserved?(byte) end))
  end

  @doc false
  def prefetch(module, params, mode) do
    entry(module, params, mode, true)
    :ok
  end

  @doc false
  def fetch(module, params, mode, page_id, token) do
    case entry(module, params, mode, false) do
      nil ->
        :not_found

      {_, _, {html, slots}, _, _} ->
        {:ok, fill(html, slots, page_id, token)}

      {_, _, html, page_marker, token_marker} ->
        {:ok, html |> String.replace(page_marker, page_id) |> String.replace(token_marker, token)}
    end
  end

  defp entry(module, params, mode, prefetch) do
    name = manifest(Config.app_module())

    if not Config.dev?() and Code.ensure_loaded?(name) do
      if built = name.lookup({module, params}) do
        Nex.StateTable.ensure(@table)
        key = {module, params, elem(built, 3)}
        current = latest(key, built)

        cond do
          expired?(current, mode) ->
            revalidate(key, current, mode)

          prefetch and is_binary(elem(current, 2)) ->
            # A concurrent refresh always wins over the original build.
            :ets.insert_new(@table, {key, prepare(built)})

          true ->
            current
        end
      end
    else
      unless prefetch, do: preview(module, params)
    end
  end

  # Keep only offsets alongside the immutable public binary, never rendered credentials.
  defp prepare({time, path, html, page, token}) do
    slots =
      for {offset, size} <- :binary.matches(html, [page, token]) do
        {offset, offset + size, binary_part(html, offset, size) == page}
      end

    {time, path, {html, slots}, page, token}
  end

  defp fill(html, slots, page, token) do
    {parts, last} =
      Enum.map_reduce(slots, 0, fn {offset, next, page?}, start ->
        {[binary_part(html, start, offset - start), if(page?, do: page, else: token)], next}
      end)

    [parts, binary_part(html, last, byte_size(html) - last)]
  end

  defp preview(module, params) do
    app = Config.app_module()
    routes = RouteDiscovery.get_routes(Config.src_path(), :pages)
    route = Enum.find(routes, &(Module.concat([app, "Pages" | &1.module_parts]) == module))

    if route && params in isolated(fn -> paths!(Map.put(route, :module, module)) end) do
      path = url!(Map.put(route, :module, module), params, routes, app)
      generate!(module, params, path)
    end
  end

  defp revalidate({module, params, _} = key, {_, path, _, _, _} = current, mode) do
    # One request per node rebuilds. Concurrent readers keep the previous version.
    case :global.trans(
           {{__MODULE__, key}, self()},
           fn ->
             latest = latest(key, current)

             if expired?(latest, mode) do
               updated = generate!(module, params, path) |> prepare()
               :ets.insert(@table, {key, updated})
               updated
             else
               latest
             end
           end,
           [node()],
           0
         ) do
      :aborted -> current
      updated -> updated
    end
  rescue
    error ->
      Logger.warning("Nex failed to regenerate #{inspect(module)}: #{Exception.message(error)}")
      latest(key, current)
  end

  defp latest(key, built) do
    case :ets.lookup(@table, key) do
      [{_, entry}] -> entry
      [] -> built
    end
  end

  defp expired?(_, :static), do: false

  defp expired?({time, _, _, _, _}, {:revalidate, seconds}),
    do: System.system_time(:millisecond) >= time + seconds * 1000

  defp generate!(module, params, path) do
    isolated(fn ->
      Process.put(:nex_static_render, true)
      page = Nex.Store.generate_page_id()
      token = Nex.Utils.generate_token()
      Nex.Store.set_page_id(page)
      Process.put(:csrf_token, token)

      req = %Nex.Req{
        query: params,
        body: nil,
        headers: %{},
        cookies: %{},
        method: "GET",
        path: path,
        private: %{}
      }

      html = Nex.Handler.Page.static_html(module, req, page, token)

      if Nex.Session.session_id() || Process.get(:nex_pending_cookies) ||
           Process.get(:csrf_token) != token ||
           Nex.Store.get_page_id() != page do
        raise ArgumentError, "Static pages cannot write request state or generate tokens"
      end

      {System.system_time(:millisecond), path, html, page, token}
    end)
  end

  # No caller cookies, session, page state or process dictionary may enter a public render.
  defp isolated(fun) do
    task =
      Task.async(fn ->
        try do
          {:ok, fun.()}
        catch
          kind, reason -> {:error, Exception.format(kind, reason, __STACKTRACE__)}
        end
      end)

    case Task.yield(task, 30_000) || Task.shutdown(task, :brutal_kill) do
      {:ok, {:ok, value}} -> value
      {:ok, {:error, message}} -> raise "Static rendering failed: #{message}"
      _ -> raise "Static rendering timed out"
    end
  end
end
