defmodule Nex.Check do
  @moduledoc "Statically checks Nex routes, request handlers, and HTMX targets."

  alias Nex.{Config, RouteDiscovery, Utils}

  @verbs [:get, :post, :put, :patch, :delete]
  @reserved_pages ~w(_app.ex _document.ex 404.ex 500.ex)
  @interpolation ~r/\#(?<braces>\{(?:[^{}"']|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|(?&braces))*\})/s
  @hx_attribute ~r/
    (?<![\w:-])hx-(?<verb>get|post|put|patch|delete)\s*=\s*
    (?<expression>\{\s*)?(?<quote>["'])
    (?<url>(?:#{Regex.source(@interpolation)}|\\.|(?!\k<quote>|\#\{).)*?)
    \k<quote>(?(expression)\s*\})
  /xs

  @doc "Checks a source tree using the configured source path and application module by default."
  def run(opts \\ []) do
    src_path = Keyword.get_lazy(opts, :src_path, &Config.src_path/0)

    src_path =
      if Path.type(src_path) == :relative,
        do: Path.relative_to_cwd(Path.expand(src_path)),
        else: src_path

    app =
      opts |> Keyword.get_lazy(:app_module, &Config.app_module/0) |> Utils.normalize_module_name()

    pages = scan(src_path, :pages)
    api = scan(src_path, :api)
    components = scan(src_path, :components)
    page_routes = routes(src_path, app, :pages, pages)
    api_routes = routes(src_path, app, :api, api)
    routes = %{pages: Enum.map(page_routes, & &1.entry), api: Enum.map(api_routes, & &1.entry)}

    issues =
      (file_issues(pages, :pages) ++
         file_issues(api, :api) ++
         file_issues(components, :components) ++
         duplicate_issues(page_routes) ++
         duplicate_issues(api_routes) ++
         hx_issues(Map.merge(pages, components), page_routes, api_routes))
      |> Enum.sort_by(&{&1.file, &1.line, &1.code, &1.message})

    %{ok: Enum.all?(issues, &(&1.severity != :error)), routes: routes, issues: issues}
  end

  defp scan(src_path, type) do
    src_path
    |> Path.join("#{type}/**/*.ex")
    |> Path.wildcard()
    |> Map.new(fn file ->
      parsed =
        with {:ok, source} <- File.read(file) do
          Code.string_to_quoted(source, token_metadata: true, literal_encoder: &encode_literal/2)
        end

      {file, parsed}
    end)
  end

  defp encode_literal(value, meta) when is_binary(value), do: {:ok, {:__block__, meta, [value]}}
  defp encode_literal(value, _meta), do: {:ok, value}

  defp routes(src_path, app, type, files) do
    prefix = if type == :pages, do: "Pages", else: "Api"

    for route <- RouteDiscovery.discover_routes(src_path, type) do
      file = route.file_path
      defs = definitions(Map.get(files, file))
      module = Enum.join([app, prefix | route.module_parts], ".")
      segments = Enum.map_join(route.pattern, "/", &segment/1)
      base = %{file: file, module: module}

      entry =
        case type do
          :pages ->
            Map.merge(base, %{path: "/" <> segments, actions: names(defs, &page_action?/1)})

          :api ->
            Map.merge(base, %{
              path: Path.join("/api", segments),
              methods: names(defs, &api_verb?/1, &String.upcase/1)
            })
        end

      Map.put(route, :entry, entry)
    end
  end

  defp segment({:static, value}), do: value
  defp segment({:dynamic, name}), do: "[#{name}]"
  defp segment({:catchall, name}), do: "[...#{name}]"
  defp segment({:optional_catchall, name}), do: "[[...#{name}]]"

  defp names(defs, filter, transform \\ &Function.identity/1) do
    defs
    |> Enum.filter(&(accepts_one?(&1.args) and filter.(&1.name)))
    |> Enum.map(&transform.(Atom.to_string(&1.name)))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp duplicate_issues(routes) do
    groups =
      Enum.group_by(routes, fn route ->
        Enum.map(route.pattern, fn
          {:static, _} = segment -> segment
          {type, _} -> type
        end)
      end)

    for {_pattern, group} <- groups,
        [first | duplicates] = Enum.sort_by(group, & &1.file_path),
        route <- duplicates do
      issue(
        :duplicate_route,
        route.file_path,
        nil,
        "Route #{route.entry.path} matches the same pattern as #{first.file_path}. Choose a distinct route."
      )
    end
  end

  defp definitions({:ok, ast}) do
    for {:defmodule, _, [_, [do: body]]} <- expressions(ast),
        {:def, meta, [head | body]} <- expressions(body),
        {name, _, args} = unguard(head),
        is_atom(name) do
      %{name: name, args: args || [], line: meta[:line], body: get_in(body, [Access.at(0), :do])}
    end
  end

  defp definitions(_), do: []
  defp expressions({:__block__, _, expressions}), do: expressions
  defp expressions(expression), do: [expression]
  defp unguard({:when, _, [head | _]}), do: head
  defp unguard(head), do: head

  defp accepts_one?(args) do
    length(args) >= 1 and Enum.count(args, &(not match?({:\\, _, _}, &1))) <= 1
  end

  defp page_action?(name), do: name not in [:mount, :render]
  defp api_verb?(name), do: name in @verbs

  defp file_issues(files, type) do
    Enum.flat_map(files, fn
      {file, {:ok, ast} = parsed} when type != :components ->
        defs = definitions(parsed)

        contract_issues(type, file, defs) ++
          legacy_api_issues(ast, file) ++
          legacy_return_issues(type, file, defs)

      {_file, {:ok, _ast}} ->
        []

      {file, {:error, {location, message, token}}} ->
        line = if is_integer(location), do: location, else: location[:line]
        [issue(:invalid_source, file, line, IO.iodata_to_binary([message, token]))]

      {file, {:error, reason}} ->
        [issue(:invalid_source, file, nil, "Cannot read source file (#{reason}).")]
    end)
  end

  defp contract_issues(:pages, file, defs) do
    if Path.basename(file) in @reserved_pages do
      []
    else
      render =
        if Enum.any?(defs, &(&1.name == :render and accepts_one?(&1.args))),
          do: [],
          else: [issue(:missing_render, file, nil, "Define a public render/1 for this page.")]

      invalid_mounts =
        for %{name: :mount, args: [arg], line: line} <- defs,
            flat_map?(arg),
            do:
              issue(
                :invalid_mount_signature,
                file,
                line,
                "Accept Nex.Req in mount/1 and read request parameters from req.query."
              )

      render ++ invalid_mounts
    end
  end

  defp contract_issues(:api, file, defs) do
    for %{name: name, args: args, line: line} <- defs,
        api_verb?(name),
        length(args) != 1 or match?([{:\\, _, _}], args) do
      issue(:invalid_api_arity, file, line, "Define #{name}/1 with one Nex.Req argument.")
    end
  end

  defp flat_map?({:%{}, _, _}), do: true
  defp flat_map?({:=, _, args}), do: Enum.any?(args, &flat_map?/1)
  defp flat_map?({:\\, _, [pattern, _default]}), do: flat_map?(pattern)
  defp flat_map?(_), do: false

  defp legacy_api_issues(ast, file) do
    {_, issues} =
      Macro.prewalk(ast, [], fn node, issues ->
        found =
          for {name, line} <- legacy_aliases(node),
              do:
                issue(
                  :legacy_api_usage,
                  file,
                  line,
                  "Nex.#{name} was removed. Use Nex response constructors and Nex.HTMX."
                )

        {node, found ++ issues}
      end)

    issues
  end

  defp legacy_aliases({:__aliases__, meta, parts}) do
    case Enum.drop_while(parts, &(&1 == Elixir)) do
      [:Nex, name | _] when name in [:Res, :Datastar] -> [{name, meta[:line]}]
      _ -> []
    end
  end

  defp legacy_aliases({{:., _, [{:__aliases__, _, [:Nex]}, :{}]}, _, aliases}) do
    for {:__aliases__, meta, [name | _]} <- aliases,
        name in [:Res, :Datastar],
        do: {name, meta[:line]}
  end

  defp legacy_aliases(_), do: []

  defp legacy_return_issues(type, file, defs) do
    for %{name: name, args: args, body: body, line: line} <- defs,
        accepts_one?(args),
        (type == :pages and name != :render) or (type == :api and api_verb?(name)),
        {value, return_line} <- legacy_returns(body, line) do
      issue(
        :legacy_return_value,
        file,
        return_line,
        "#{name}/1 returns legacy value #{value}. Return a Nex.Response instead."
      )
    end
  end

  defp legacy_returns({:__block__, _, expressions}, line),
    do: legacy_returns(List.last(expressions), line)

  defp legacy_returns({:=, _, [_, value]}, line), do: legacy_returns(value, line)

  defp legacy_returns({form, meta, args}, line)
       when form in [:if, :unless, :case, :cond, :with, :try, :receive] and is_list(args) do
    branches = List.last(args)

    for {key, branch} <- List.wrap(branches),
        key in [:do, :else, :rescue, :catch] or (key == :after and form == :receive),
        {value, return_line} <- legacy_branch(branch, meta[:line] || line),
        do: {value, return_line}
  end

  defp legacy_returns({kind, _}, line) when kind in [:redirect, :refresh], do: [{kind, line}]

  defp legacy_returns({:{}, meta, [:redirect, _, _]}, line),
    do: [{:redirect, meta[:line] || line}]

  defp legacy_returns(value, line) when value in [:not_found, :empty], do: [{value, line}]
  defp legacy_returns(_, _), do: []

  defp legacy_branch([{:->, _, _} | _] = clauses, line) do
    Enum.flat_map(clauses, fn {:->, meta, [_, body]} ->
      legacy_returns(body, meta[:line] || line)
    end)
  end

  defp legacy_branch(body, line), do: legacy_returns(body, line)

  defp hx_issues(files, pages, api) do
    for {file, {:ok, ast}} <- files,
        {method, url, line} <- hx_targets(ast),
        path = target_path(url),
        path not in ["", "__dyn__"],
        segments = path |> String.split("/", trim: true) |> Enum.map(&URI.decode/1),
        not reachable?(method, segments, pages, api) do
      hint =
        if method == "get",
          do: "Use an existing page, static asset, or GET API route.",
          else:
            "Use an explicit page action or an API route with #{String.upcase(method)} support."

      issue(
        :broken_hx_target,
        file,
        line,
        "hx-#{method} target #{inspect(url)} is unreachable. #{hint}"
      )
    end
  end

  defp hx_targets(ast) do
    {_, targets} =
      Macro.prewalk(ast, [], fn node, targets ->
        case template(node) do
          {text, line} ->
            matches =
              for [verb, {offset, _}, url] <-
                    Regex.scan(@hx_attribute, text, capture: ["verb", 0, "url"], return: :index) do
                # Keep the opening attribute's line, even if its value spans several lines.
                {slice(text, verb), slice(text, url),
                 line + length(:binary.matches(binary_part(text, 0, offset), "\n"))}
              end

            {node, matches ++ targets}

          nil ->
            {node, targets}
        end
      end)

    targets
  end

  defp template({:__block__, meta, [text]}) when is_binary(text),
    do: {text, template_line(meta)}

  defp template({sigil, meta, [{:<<>>, _, parts}, _]})
       when sigil in [:sigil_H, :sigil_S, :sigil_s],
       do: template({:<<>>, meta, parts})

  defp template({:<<>>, meta, parts}) when is_list(parts) do
    if meta[:delimiter] do
      {Enum.map_join(parts, fn
         part when is_binary(part) ->
           part

         {:"::", _, [{{:., _, [Kernel, :to_string]}, _, [expression]}, _]} ->
           "\#{" <> Macro.to_string(expression) <> "}"
       end), template_line(meta)}
    end
  end

  defp template(_), do: nil

  defp template_line(meta),
    do: meta[:line] + if(meta[:delimiter] == ~s(""") or meta[:delimiter] == "'''", do: 1, else: 0)

  defp slice(text, {offset, length}), do: binary_part(text, offset, length)

  defp target_path(url) do
    url = String.trim(url)

    if Regex.match?(~r{^(https?:)?//}i, url) do
      ""
    else
      @interpolation
      |> Regex.replace(url, "__dyn__")
      |> String.split(["?", "#"], parts: 2)
      |> hd()
    end
  end

  defp reachable?(method, ["api" | path], _pages, api),
    do: String.upcase(method) in (match_entry(api, path, "Api")[:methods] || [])

  defp reachable?("get", ["static" | _], _pages, _api), do: true
  defp reachable?("get", path, pages, _api), do: match_entry(pages, path, "Pages") != nil

  defp reachable?(_method, [action], pages, _api) do
    Enum.any?(pages, &(&1.module_parts == ["Index"] and action in &1.entry.actions))
  end

  defp reachable?(_method, [_ | _] = segments, pages, _api) do
    {path, [action]} = Enum.split(segments, -1)
    action in (match_entry(pages, path, "Pages")[:actions] || [])
  end

  defp reachable?(_method, [], _pages, _api), do: false

  defp match_entry(routes, path, prefix) do
    with {:ok, name, _} <- RouteDiscovery.match_route(routes, path, "", prefix),
         route when not is_nil(route) <-
           Enum.find(routes, &(Enum.join(["", prefix | &1.module_parts], ".") == name)) do
      route.entry
    else
      _ -> nil
    end
  end

  defp issue(code, file, line, message),
    do: %{severity: :error, code: code, file: file, line: line, message: message}
end
