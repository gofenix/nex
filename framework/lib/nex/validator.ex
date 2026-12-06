defmodule Nex.Validator do
  @moduledoc "Validates request parameters against per-field rules."

  @formats %{
    email: {~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/, "must be a valid email"},
    url: {~r/^https?:\/\/.+/, "must be a valid URL"}
  }
  @type validation_error :: {String.t(), String.t()}
  @type validation_result :: {:ok, map()} | {:error, [validation_error()]}
  @doc "Validates params against a schema and returns all field errors."
  @spec validate(map(), map()) :: validation_result()
  def validate(params, schema) when is_map(params) and is_map(schema) do
    errors =
      for {field, rules} <- schema,
          rule <- rules,
          {:error, message} <- [error(rule, Map.get(params, field))],
          do: {field, message}
    if errors == [], do: {:ok, params}, else: {:error, errors}
  end

  @doc "Returns validated params or raises on validation failure."
  @spec validate!(map(), map()) :: map()
  def validate!(params, schema) do
    case validate(params, schema) do
      {:ok, valid} -> valid
      {:error, errors} -> raise ArgumentError, inspect(errors)
    end
  end
  defp error({:required, _}, value), do: error(:required, value)
  defp error(:required, value), do: reject(value not in [nil, ""], "is required")
  defp error(:string, value), do: reject(is_nil(value) or is_binary(value), "must be a string")
  defp error(:number, value), do: reject(is_nil(value) or is_number(value), "must be a number")
  defp error(:boolean, value), do: reject(is_nil(value) or is_boolean(value), "must be a boolean")

  for {rule, {pattern, message}} <- @formats do
    defp error(unquote(rule), value),
      do: format_error(value, unquote(Macro.escape(pattern)), unquote(message))
  end
  defp error({:format, pattern}, value) when is_binary(pattern),
    do: error({:format, Regex.compile!(pattern)}, value)
  defp error({:format, pattern}, value), do: format_error(value, pattern, "must match format")
  defp error({rule, bound}, value) when rule in [:min, :max] and is_number(bound) do
    case value do
      n when is_number(n) -> bounds(rule, n, bound, "")
      s when is_binary(s) -> bounds(rule, String.length(s), bound, " characters")
      _ -> nil
    end
  end
  defp error({:in, values}, value) when is_list(values) do
    if value != nil and value not in values,
      do: {:error, "must be one of: #{Enum.join(values, ", ")}"}
  end
  defp error({fun, opts}, value) when is_function(fun, 2),
    do: custom_error(value, fn -> fun.(value, opts) end)
  defp error({fun, _}, value) when is_function(fun, 1),
    do: custom_error(value, fn -> fun.(value) end)
  defp error(rule, _), do: {:error, "unknown validator: #{inspect(rule)}"}
  defp reject(true, _message), do: nil
  defp reject(false, message), do: {:error, message}
  defp bounds(:min, value, min, suffix),
    do: reject(value >= min, "must be at least #{min}#{suffix}")
  defp bounds(:max, value, max, suffix),
    do: reject(value <= max, "must be at most #{max}#{suffix}")
  defp format_error(nil, _pattern, _message), do: nil
  defp format_error(value, pattern, message),
    do: reject(Regex.run(pattern, to_string(value)) != nil, message)
  defp custom_error(nil, _validate), do: nil
  defp custom_error(_value, validate), do: custom_result(validate.())
  defp custom_result(result) do
    case result do
      :ok -> nil
      {:ok, _} -> nil
      {:error, _} = error -> error
      message when is_binary(message) -> {:error, message}
      _ -> {:error, "is invalid"}
    end
  end
end
