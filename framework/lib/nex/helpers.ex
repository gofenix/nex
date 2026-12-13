defmodule Nex.Helpers do
  @moduledoc "Common formatting helpers automatically imported into all Nex page and component modules."

  @doc "Renders a native link with optional HTMX navigation and static prefetch hints."
  defdelegate link(assigns), to: Nex.Navigation

  @type date_input :: Date.t() | NaiveDateTime.t() | DateTime.t() | String.t() | nil
  @doc "Formats a number with k/M suffix for compact display."
  @spec format_number(integer() | float() | nil) :: String.t()
  def format_number(nil), do: "0"

  for {scale, suffix} <- [{1_000_000_000, "B"}, {1_000_000, "M"}, {1_000, "k"}] do
    def format_number(n) when is_integer(n) and n >= unquote(scale),
      do: format_float(n / unquote(scale)) <> unquote(suffix)
  end
  def format_number(n) when is_integer(n), do: "#{n}"
  def format_number(n) when is_float(n), do: format_number(round(n))
  def format_number(n), do: "#{n}"
  defp format_float(n), do: to_string(:io_lib.format("~.1f", [Float.round(n, 1)]))
  @doc "Formats a date or datetime to a human-readable string."
  @spec format_date(date_input()) :: String.t()
  def format_date(nil), do: ""

  def format_date(%module{} = date) when module in [Date, DateTime, NaiveDateTime],
    do: Calendar.strftime(date, "%b %d, %Y")
  def format_date(value) when is_binary(value) do
    case Date.from_iso8601(String.slice(value, 0, 10)) do
      {:ok, date} -> format_date(date)
      _ -> value
    end
  end

  def format_date(_), do: ""
  @doc "Truncates a string to the given length, appending an ellipsis if truncated."
  @spec truncate(String.t() | nil, pos_integer(), keyword()) :: String.t()
  def truncate(str, length, opts \\ [])
  def truncate(nil, _length, _opts), do: ""

  def truncate(str, length, opts) when is_binary(str) and is_integer(length) do
    omission = Keyword.get(opts, :omission, "...")
    if String.length(str) <= length,
      do: str,
      else: String.slice(str, 0, max(0, length - String.length(omission))) <> omission
  end
  @doc "Returns the singular or plural form of a word based on count."
  @spec pluralize(integer(), String.t(), String.t()) :: String.t()
  def pluralize(count, singular, plural) when is_integer(count) do
    "#{count} #{if count == 1, do: singular, else: plural}"
  end

  @doc "Builds a CSS class string from a list of values, filtering out falsy entries."
  @spec clsx([String.t() | {String.t(), boolean()} | nil | false]) :: String.t()
  def clsx(list) when is_list(list) do
    list
    |> Enum.flat_map(fn
      {class, true} when is_binary(class) -> [class]
      {_class, _} -> []
      class when is_binary(class) and class != "" -> [class]
      _ -> []
    end)
    |> Enum.join(" ")
  end

  @doc "Returns a relative time string from a past datetime."
  @spec time_ago(date_input()) :: String.t()
  def time_ago(nil), do: ""
  def time_ago(%Date{} = date), do: date |> NaiveDateTime.new!(~T[00:00:00]) |> time_ago()
  def time_ago(%NaiveDateTime{} = date), do: date |> DateTime.from_naive!("Etc/UTC") |> time_ago()

  def time_ago(%DateTime{} = date),
    do: relative_time(DateTime.diff(DateTime.utc_now(), date, :second))

  def time_ago(s) when is_binary(s) do
    case DateTime.from_iso8601(s) do
      {:ok, dt, _} -> time_ago(dt)
      _ -> ""
    end
  end

  def time_ago(_), do: ""
  defp relative_time(seconds) when seconds < 60, do: "just now"

  for {limit, scale, unit} <- [
        {3_600, 60, "minute"},
        {86_400, 3_600, "hour"},
        {604_800, 86_400, "day"},
        {2_592_000, 604_800, "week"},
        {:infinity, 2_592_000, "month"}
      ] do
    defp relative_time(seconds) when seconds < unquote(limit),
      do: pluralize(div(seconds, unquote(scale)), unquote(unit), unquote(unit <> "s")) <> " ago"
  end

  @doc "Builds CSS classes with template support."
  @spec class(String.t(), [String.t() | nil | false]) :: String.t()
  def class(template, values) when is_binary(template) and is_list(values) do
    values
    |> Enum.filter(& &1)
    |> Enum.map(fn val -> String.replace(template, "&", to_string(val)) end)
    |> Enum.join(" ")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  @doc "Builds HTML attributes from a keyword list, filtering out nil/false values."
  @spec attrs([{atom() | String.t(), term()}]) :: String.t()
  def attrs(attrs) when is_list(attrs) do
    attrs
    |> Stream.reject(fn {_key, value} -> value in [nil, false] end)
    |> Enum.map_join(" ", &attribute/1)
  end
  defp attribute({key, true}), do: attr_key(key)
  defp attribute({key, value}) do
    text = if is_binary(value) or is_number(value), do: to_string(value), else: inspect(value)
    ~s(#{attr_key(key)}="#{html_escape_attr(text)}")
  end
  defp html_escape_attr(text) when is_binary(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("\"", "&quot;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
  defp attr_key(key) when is_atom(key) do
    key
    |> Atom.to_string()
    |> String.replace("_", "-")
  end
  defp attr_key(key) when is_binary(key), do: key
end
