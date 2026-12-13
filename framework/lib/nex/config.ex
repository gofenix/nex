defmodule Nex.Config do
  @moduledoc "Application-level configuration for Nex."
  @options [
    :app_module,
    :src_path,
    :priv_dir,
    :env,
    :plugs,
    :rate_limit,
    :error_page_module,
    :state_node
  ]
  @doc "Updates the supplied framework options, leaving other options unchanged."
  def configure(opts) do
    unless Keyword.keyword?(opts) do
      raise ArgumentError, "expected Nex options as a keyword list, got: #{inspect(opts)}"
    end

    unknown = Enum.reject(Keyword.keys(opts), &(&1 in @options))

    if unknown != [],
      do: raise(ArgumentError, "unknown Nex configuration keys: #{inspect(unknown)}")

    for {:state_node, name} <- opts do
      unless name in [nil, :mnesia] or
               (is_atom(name) and name != :nonode@nohost and
                  Regex.match?(~r/^[^@\s]+@[^@\s]+$/, Atom.to_string(name))) do
        raise ArgumentError, "expected :state_node to be a node name atom, :mnesia or nil"
      end
    end

    Enum.each(opts, fn {key, value} -> Application.put_env(:nex_core, key, value) end)
  end

  @doc "The authoritative state node, :mnesia for replication, or nil for local ETS."
  def state_node, do: Application.get_env(:nex_core, :state_node)

  @doc "Returns the application module name."
  def app_module do
    raw = Application.get_env(:nex_core, :app_module, "MyApp")

    case raw do
      "Elixir." <> _ -> Nex.Utils.normalize_module_name(raw)
      name when is_binary(name) -> name
      _ -> cached_app_module(raw)
    end
  end

  defp cached_app_module(raw) do
    case :persistent_term.get({__MODULE__, :app_module}, nil) do
      {^raw, normalized} -> normalized
      _ -> cache_app_module(raw)
    end
  end

  defp cache_app_module(raw) do
    normalized = Nex.Utils.normalize_module_name(raw)
    :persistent_term.put({__MODULE__, :app_module}, {raw, normalized})
    normalized
  end

  @doc "Returns the source path for routes."
  def src_path, do: Application.get_env(:nex_core, :src_path, "src")
  @doc "Returns the configured private directory, or nil to use the application default."
  def priv_dir, do: Application.get_env(:nex_core, :priv_dir)
  @doc "Returns whether running in dev environment."
  def dev?, do: Application.get_env(:nex_core, :env, :prod) == :dev
  @doc "Returns the ordered list of middleware plugs."
  def plugs, do: Application.get_env(:nex_core, :plugs, [])
  @doc "Returns the rate limiter defaults."
  def rate_limit, do: Application.get_env(:nex_core, :rate_limit, [])
  @doc "Returns the error page module if configured."
  def error_page_module, do: Application.get_env(:nex_core, :error_page_module)
end
