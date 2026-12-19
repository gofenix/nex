defmodule Nex.Check do
  @moduledoc "Statically checks Nex routes, page callbacks, and request handlers."

  alias Nex.{Config, RouteDiscovery, Signature, Utils}

  @verbs RouteDiscovery.api_methods()
  @doc "Checks a source tree using the configured source path and application module by default."
  def run(opts \\ []) do
    {report, _inventory} = analyze(opts)
    report
  end

  @doc false
  def analyze(opts) do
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
      (source_issues(src_path) ++
         route_issues(page_routes, pages) ++
         route_issues(api_routes, api) ++
         file_issues(pages, :pages, page_routes) ++
         file_issues(api, :api, api_routes) ++
         file_issues(components, :components, []))
      |> Enum.sort_by(&{&1.file, &1.line, &1.code, &1.message})

    report = %{ok: Enum.all?(issues, &(&1.severity != :error)), routes: routes, issues: issues}
    {report, %{pages: page_routes, api: api_routes}}
  end

  @doc false
  def inventory(src_path, app, type), do: routes(src_path, app, type, scan(src_path, type))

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
      module = Enum.join([app, prefix | route.module_parts], ".")
      info = module_info(files[file], module)
      groups = Enum.group_by(info.defs, & &1.name)
      segments = Enum.map_join(route.pattern, "/", &segment/1)
      base = %{file: file, module: module}

      entry =
        case type do
          :pages when info.live? ->
            Map.merge(base, %{path: "/" <> segments, actions: []})

          :pages ->
            Map.merge(base, %{
              path: "/" <> segments,
              actions:
                names(groups, fn name, clauses ->
                  RouteDiscovery.action?(name) and Signature.action?(clauses)
                end)
            })

          :api ->
            Map.merge(base, %{
              path: Path.join("/api", segments),
              methods:
                names(
                  groups,
                  fn name, clauses ->
                    api_verb?(name) and
                      Signature.covers?(clauses, Signature.api_methods(name, groups))
                  end,
                  &String.upcase/1
                )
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
    for({name, clauses} <- defs, filter.(name, clauses), do: transform.(Atom.to_string(name)))
    |> Enum.sort()
  end

  defp source_issues(src) do
    if Enum.any?(["pages", "api"], &File.dir?(Path.join(src, &1))),
      do: [],
      else: [issue(:missing_source, src, nil, "Expected a pages or api directory under #{src}.")]
  end

  defp route_issues(routes, files) do
    invalid =
      for route <- routes,
          {:ok, ast} <- [files[route.file_path]],
          message <- validation_errors(route, ast) do
        issue(:invalid_route, route.file_path, nil, message)
      end

    invalid ++ duplicate_issues(routes)
  end

  defp validation_errors(route, ast) do
    names = route.param_names

    modules =
      for {:defmodule, _, [name, _]} <- expressions(ast),
          do: String.trim_leading(Macro.to_string(name), "Elixir.")

    checks = [
      {Map.has_key?(route.entry, :actions) and reserved_path?(route.pattern),
       "This page path is reserved by the framework."},
      {route.entry.module not in modules, "Expected module #{route.entry.module}."},
      {Enum.uniq(names) != names, "Route parameter names must be unique."},
      {Enum.any?(names, &(&1 == "")), "Route parameters must have a name."},
      {Enum.any?(Enum.drop(route.pattern, -1), fn {kind, _} ->
         kind in [:catchall, :optional_catchall]
       end), "A catch-all must be the final route segment."}
    ]

    for {true, message} <- checks, do: message
  end

  defp reserved_path?([{:static, prefix} | _]) when prefix in ["api", "ws", "static"], do: true

  defp reserved_path?(static: "nex", static: suffix)
       when suffix in ["live-reload", "live-reload-ws"], do: true

  defp reserved_path?(_), do: false

  defp duplicate_issues(routes) do
    by_module = Enum.group_by(routes, & &1.entry.module)

    conflicts =
      for {name, [_, second | _]} <- by_module do
        issue(:duplicate_module, second.file_path, nil, "Multiple routes map to #{name}.")
      end

    groups =
      Enum.reduce(routes, %{}, fn route, groups ->
        pattern =
          Enum.map(route.pattern, fn
            {:static, _} = segment -> segment
            {:optional_catchall, _} -> :catchall
            {type, _} -> type
          end)

        groups = Map.update(groups, pattern, [route], &[route | &1])

        if match?({:optional_catchall, _}, List.last(route.pattern)),
          do: Map.update(groups, Enum.drop(pattern, -1), [route], &[route | &1]),
          else: groups
      end)

    duplicates =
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

    conflicts ++ Enum.uniq(duplicates)
  end

  defp module_info({:ok, ast}, expected), do: Signature.inspect_module(ast, expected)
  defp module_info(_, _), do: %{defs: [], live?: false}

  defp expressions({:__block__, _, expressions}), do: expressions
  defp expressions(expression), do: [expression]

  defp accepts_one?(args) do
    length(args) >= 1 and Enum.count(args, &(not match?({:\\, _, _}, &1))) <= 1
  end

  defp api_verb?(name), do: name in @verbs

  defp file_issues(files, type, routes) do
    modules = Map.new(routes, &{&1.file_path, &1.entry.module})

    Enum.flat_map(files, fn
      {file, {:ok, ast} = parsed} when type != :components ->
        %{defs: defs, live?: live?} = module_info(parsed, modules[file])
        kind = if type == :pages and live? and modules[file] != nil, do: :live, else: type

        contract_issues(kind, file, defs) ++
          legacy_api_issues(ast, file) ++
          legacy_return_issues(kind, file, defs)

      {_file, {:ok, _ast}} ->
        []

      {file, {:error, {location, message, token}}} ->
        line = if is_integer(location), do: location, else: location[:line]
        [issue(:invalid_source, file, line, IO.iodata_to_binary([message, token]))]

      {file, {:error, reason}} ->
        [issue(:invalid_source, file, nil, "Cannot read source file (#{reason}).")]
    end)
  end

  defp contract_issues(kind, file, defs) when kind in [:pages, :live] do
    if RouteDiscovery.reserved_file?(Path.basename(file)) do
      []
    else
      groups = Enum.group_by(defs, & &1.name)
      render = Map.get(groups, :render, [])

      expected_render = if kind == :live, do: "render() or render(assigns)", else: "render/1"

      missing =
        if Enum.any?(render, &(accepts_one?(&1.args) or (kind == :live and &1.args == []))),
          do: [],
          else: [
            issue(:missing_render, file, nil, "Define a public #{expected_render} for this page.")
          ]

      missing ++
        Enum.flat_map(groups, fn
          {:render, clauses} ->
            invalid_clauses(
              Enum.filter(clauses, &accepts_one?(&1.args)),
              [:render],
              file,
              :invalid_render_signature,
              "Accept an assigns map in render/1."
            )

          {:mount, clauses} ->
            clauses =
              if kind == :live,
                do: Enum.reject(clauses, &(length(&1.args) in [0, 3])),
                else: clauses

            invalid_clauses(
              clauses,
              ~w(GET HEAD),
              file,
              :invalid_mount_signature,
              "Accept Nex.Req for GET and HEAD in mount/1 and read request parameters from req.query."
            )

          {:render_mode, clauses} when kind == :live ->
            for %{args: [], line: line, body: mode} <- clauses, mode != :ssr do
              issue(
                :invalid_render_mode,
                file,
                line,
                "Nex.Page requires request-time rendering. Remove render_mode/0 or return :ssr."
              )
            end

          _ when kind == :live ->
            []

          {name, clauses} ->
            if RouteDiscovery.action?(name), do: action_issues(file, name, clauses), else: []
        end)
    end
  end

  defp contract_issues(:api, file, defs) do
    groups = Enum.group_by(defs, & &1.name)

    for {name, clauses} <- groups,
        api_verb?(name),
        methods = Signature.api_methods(name, groups),
        issue <-
          invalid_clauses(
            clauses,
            methods,
            file,
            :invalid_api_arity,
            "Define #{name}/1 with one Nex.Req argument matching #{Enum.join(methods, " and ")}."
          ),
        do: issue
  end

  defp invalid_clauses(clauses, role, file, code, message) do
    case Signature.coverage(clauses, role) do
      :ok -> []
      {:unknown, clause} -> guard_warning(file, clause)
      :error -> Enum.map(clauses, &issue(code, file, &1.line, message))
    end
  end

  defp action_issues(file, name, clauses) do
    case Signature.action_coverage(clauses) do
      :ok ->
        []

      {:unknown, clause} ->
        guard_warning(file, clause)

      :error ->
        for clause <- clauses, accepts_one?(clause.args), reduce: [] do
          issues ->
            cond do
              Signature.suspect?(clause) ->
                warning =
                  issue(
                    :unregistered_action,
                    file,
                    clause.line,
                    "#{name}/1 is not registered. Use req, _req or %Nex.Req{} for a page action, or defp for a helper."
                  )

                [%{warning | severity: :warning} | issues]

              Signature.helper?(clause) ->
                issues

              true ->
                [
                  issue(
                    :invalid_action_signature,
                    file,
                    clause.line,
                    "Accept POST, PUT, PATCH and DELETE in #{name}/1 using req, _req or %Nex.Req{}."
                  )
                  | issues
                ]
            end
        end
    end
  end

  defp guard_warning(file, clause) do
    [
      issue(
        :unverified_guard,
        file,
        clause.line,
        "Cannot verify the guard on #{clause.name}/1 or its argument pattern for every input. Add a fallback clause or validate required fields inside the function.",
        :warning
      )
    ]
  end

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
                  "Nex.#{name} was removed. Use Nex response constructors."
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
        accepts_one?(args) or (type == :live and args == []),
        (type == :live and name == :mount) or
          (type == :pages and (name == :mount or RouteDiscovery.action?(name))) or
          (type == :api and api_verb?(name)),
        {value, return_line} <- legacy_returns(body, line) do
      issue(
        :legacy_return_value,
        file,
        return_line,
        "#{name}/#{length(args)} returns legacy value #{value}. Return a Nex.Response instead."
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

  defp issue(code, file, line, message, severity \\ :error),
    do: %{severity: severity, code: code, file: file, line: line, message: message}
end
