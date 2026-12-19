defmodule Nex.Signature do
  @moduledoc false

  # Read lexical aliases and literal values without expanding or running application macros.
  def definitions(ast, expected), do: inspect_module(ast, expected).defs

  def inspect_module(ast, expected) do
    entries =
      collect(ast, %{}, fn
        {:defmodule, _, [module, [do: body]]}, aliases ->
          if is_nil(expected) or
               String.trim_leading(Macro.to_string(module), "Elixir.") == expected,
             do: collect(body, aliases, &entry/2),
             else: []

        _, _ ->
          []
      end)

    %{live?: :live in entries, defs: Enum.reject(entries, &(&1 == :live))}
  end

  defp entry({:use, _, [{:__aliases__, _, parts} | _]}, aliases) do
    if resolve(parts, aliases) == [:Nex, :Page], do: [:live], else: []
  end

  defp entry(expression, aliases), do: definition(expression, aliases)

  defp collect(ast, aliases, callback) do
    expressions =
      case ast do
        {:__block__, _, list} -> list
        expression -> [expression]
      end

    {defs, _} =
      Enum.flat_map_reduce(expressions, aliases, fn
        {:alias, _, [target | opts]}, env -> {[], put_alias(env, target, List.first(opts) || [])}
        expression, env -> {callback.(expression, env), env}
      end)

    defs
  end

  defp put_alias(env, {{:., _, [{:__aliases__, _, prefix}, :{}]}, _, children}, _) do
    Enum.reduce(children, env, fn
      {:__aliases__, _, parts}, acc -> put_alias(acc, {:__aliases__, [], prefix ++ parts}, [])
      _, acc -> acc
    end)
  end

  defp put_alias(env, {:__aliases__, _, parts}, opts) when is_list(opts) do
    key =
      case Keyword.get(opts, :as) do
        {:__aliases__, _, [name]} -> name
        _ -> List.last(parts)
      end

    Map.put(env, key, resolve(parts, env))
  end

  defp put_alias(env, _, _), do: env

  defp resolve([Elixir | parts], _), do: parts
  defp resolve([first | tail], env), do: Map.get(env, first, [first]) ++ tail

  defp definition({:def, meta, [head | body]}, aliases) do
    normalized =
      Macro.prewalk(head, fn
        {:__aliases__, _, parts} -> {:__aliases__, [], resolve(parts, aliases)}
        {:__block__, _, [value]} when is_binary(value) -> value
        other -> other
      end)

    {{name, _, args}, guard} =
      case normalized do
        {:when, _, [call, condition]} -> {call, condition}
        call -> {call, true}
      end

    [
      %{
        name: name,
        args: args || [],
        guard: guard,
        line: meta[:line],
        body: get_in(body, [Access.at(0), :do])
      }
    ]
  end

  defp definition(_, _), do: []

  def api_methods(:get, groups) do
    if covers?(Map.get(groups, :head, []), ["HEAD"]), do: ["GET"], else: ["GET", "HEAD"]
  end

  def api_methods(name, _groups), do: [name |> Atom.to_string() |> String.upcase()]

  def covers?(clauses, methods), do: coverage(clauses, methods) != :error

  def coverage(clauses, methods) do
    Enum.reduce_while(methods, :ok, fn method, status ->
      results = Enum.map(clauses, &match_guard(&1, method))

      cond do
        true in results ->
          {:cont, status}

        :unknown in results ->
          index = Enum.find_index(results, &(&1 == :unknown))
          {:cont, {:unknown, Enum.at(clauses, index)}}

        true ->
          {:halt, :error}
      end
    end)
  end

  defp match_guard(%{args: [arg], guard: guard}, method) do
    type = if method == :render, do: :map, else: {:req, method}

    case bind(arg, type, {%{}, false}) do
      :error -> false
      {vars, partial?} -> coverage_result(partial?, condition(guard, vars))
    end
  end

  defp match_guard(_, _), do: false

  defp coverage_result(_, outcome) when outcome in [false, :invalid], do: false
  defp coverage_result(true, _), do: :unknown
  defp coverage_result(false, outcome), do: outcome

  def action?(clauses), do: action_coverage(clauses) != :error

  def action_coverage(clauses) do
    explicit =
      Enum.filter(clauses, fn
        %{args: [arg]} -> explicit?(arg)
        _ -> false
      end)

    methods = ~w(POST PUT PATCH DELETE)
    # A fallback can complete an already registered action, never register a helper.
    case coverage(explicit, methods) do
      {:unknown, _} -> coverage(clauses, methods)
      result -> result
    end
  end

  defp explicit?({:=, _, [a, b]}), do: explicit?(a) or explicit?(b)
  defp explicit?({:%, _, [{:__aliases__, _, [:Nex, :Req]}, _]}), do: true
  defp explicit?({name, _, context}) when is_atom(context), do: name in [:req, :_req]
  defp explicit?(_), do: false

  def suspect?(%{args: [{name, _, context}], body: body}) when is_atom(context) do
    name not in [:req, :_req] and
      (name in [:request, :_request] or
         Enum.any?(Macro.prewalker(body), fn
           {{:., _, [{^name, _, _}, field]}, _, []} when field in [:body, :query] -> true
           _ -> false
         end))
  end

  def suspect?(_), do: false

  def helper?(%{args: [{:=, _, [left, right]}]}), do: other_struct?(left) or other_struct?(right)
  def helper?(%{args: [{name, _, context}]}) when is_atom(context), do: name not in [:req, :_req]
  def helper?(%{args: [arg]}), do: other_struct?(arg)
  def helper?(_), do: false

  defp other_struct?({:%, _, [{:__aliases__, _, parts}, _]}), do: parts != [:Nex, :Req]
  defp other_struct?(_), do: false

  # Track possible partial matches alongside the types available to guards.
  defp bind(_, :invalid, _), do: :error
  defp bind(_, _, :error), do: :error

  defp bind({:=, _, [left, right]}, type, state),
    do: bind(right, type, bind(left, type, state))

  defp bind({:_, _, context}, _, state) when is_atom(context), do: state

  defp bind({name, _, context}, type, {vars, partial?}) when is_atom(context) and is_atom(name),
    do: {Map.put(vars, name, type), partial? or Map.has_key?(vars, name)}

  defp bind(
         {:%, _, [{:__aliases__, _, [:Nex, :Req]}, fields]},
         {:req, _} = type,
         state
       ),
       do: bind(fields, type, state)

  defp bind({:%{}, _, fields}, {:req, _} = type, state) do
    Enum.reduce(fields, state, fn {key, pattern}, acc ->
      bind(pattern, field(type, key), acc)
    end)
  end

  defp bind({:%{}, _, []}, :map, state), do: state
  defp bind({:%{}, _, _}, :map, {vars, _}), do: {vars, true}
  defp bind(_, :unknown, {vars, _}), do: {vars, true}
  defp bind(value, {:literal, value}, state), do: state
  defp bind(value, :binary, {vars, _}) when is_binary(value), do: {vars, true}
  defp bind({:<<>>, _, _}, :binary, {vars, _}), do: {vars, true}
  defp bind(_, _, _), do: :error

  defp field({:req, _}, :__struct__), do: {:literal, Nex.Req}
  defp field({:req, method}, :method), do: {:literal, method}
  defp field({:req, _}, :path), do: :binary
  defp field({:req, _}, key) when key in [:query, :headers, :cookies, :private], do: :map
  defp field({:req, _}, :body), do: :unknown
  defp field({:req, _}, _), do: :invalid
  defp field(:invalid, _), do: :invalid
  defp field(_, _), do: :unknown

  # A guard we cannot prove false must not prevent a valid application from building.
  defp value({:__aliases__, _, [:Nex, :Req]}, _), do: {:literal, Nex.Req}
  defp value({name, _, context}, vars) when is_atom(context), do: Map.get(vars, name, :unknown)
  defp value({{:., _, [base, key]}, _, []}, vars), do: field(value(base, vars), key)

  defp value(literal, _) when is_binary(literal) or is_atom(literal) or is_number(literal),
    do: {:literal, literal}

  defp value(list, _) when is_list(list), do: :list
  defp value({:%{}, _, _}, _), do: :map
  defp value({:{}, _, _}, _), do: :tuple
  defp value({_, _}, _), do: :tuple
  defp value(_, _), do: :unknown

  defp kind({:req, _}), do: :map
  defp kind({:literal, value}) when is_binary(value), do: :binary
  defp kind({:literal, value}) when is_number(value), do: :number
  defp kind({:literal, value}) when is_atom(value), do: :atom
  defp kind(type), do: type

  defp equal?({:literal, x}, {:literal, y}, strict), do: if(strict, do: x === y, else: x == y)

  defp equal?(left, right, _) do
    cond do
      :invalid in [left, right] -> :invalid
      :unknown in [left, right] -> :unknown
      kind(left) != kind(right) -> false
      true -> :unknown
    end
  end

  defp condition(bool, _) when is_boolean(bool), do: bool
  defp condition({:not, _, [expr]}, vars), do: negate(condition(expr, vars))

  defp condition({op, _, [a, b]}, vars) when op in [:and, :or, :when] do
    combine(op, condition(a, vars), condition(b, vars))
  end

  defp condition({op, _, [a, b]}, vars) when op in [:==, :===, :!=, :!==] do
    result = equal?(value(a, vars), value(b, vars), op in [:===, :!==])
    if op in [:==, :===], do: result, else: negate(result)
  end

  defp condition({:in, _, [left, list]}, vars) when is_list(list) do
    subject = value(left, vars)

    Enum.reduce(list, false, fn item, acc ->
      combine(:or, acc, equal?(subject, value(item, vars), true))
    end)
  end

  defp condition({:is_struct, _, [arg, {:__aliases__, _, parts}]}, vars) do
    case value(arg, vars) do
      {:req, _} -> parts == [:Nex, :Req]
      :invalid -> :invalid
      _ -> :unknown
    end
  end

  defp condition({test, _, [arg]}, vars)
       when test in [
              :is_map,
              :is_list,
              :is_binary,
              :is_struct,
              :is_atom,
              :is_number,
              :is_integer,
              :is_float,
              :is_nil,
              :is_tuple,
              :is_boolean,
              :is_bitstring,
              :is_function,
              :is_pid,
              :is_port,
              :is_reference
            ] do
    case value(arg, vars) do
      {:req, _} -> test in [:is_map, :is_struct]
      :invalid -> :invalid
      :map when test == :is_struct -> :unknown
      :map -> test == :is_map
      :binary -> test in [:is_binary, :is_bitstring]
      {:literal, value} when is_binary(value) -> test in [:is_binary, :is_bitstring]
      _ -> :unknown
    end
  end

  defp condition(_, _), do: :unknown

  # An exception aborts one guard, even under negation. A new "when" starts
  # an independent guard, while "or" evaluates the right side only on false.
  defp combine(:when, true, _), do: true
  defp combine(:when, _, true), do: true
  defp combine(:when, :unknown, _), do: :unknown
  defp combine(:when, _, right), do: right
  defp combine(:and, true, right), do: right
  defp combine(:or, false, right), do: right
  defp combine(_, left, _), do: left

  defp negate(:invalid), do: :invalid
  defp negate(:unknown), do: :unknown
  defp negate(bool), do: not bool
end
