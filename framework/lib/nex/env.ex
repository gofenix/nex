defmodule Nex.Env do
  @moduledoc "Loads .env files and reads typed environment variables."
  require Logger
  @doc "Loads .env and .env.<environment> from the detected or supplied project root."
  def init(opts \\ []) do
    env = opts[:env] || current_env()
    root = opts[:project_root] || detect_project_root()
    files =
      Enum.filter([Path.join(root, ".env"), Path.join(root, ".env.#{env}")], &File.exists?/1)
    if files == [],
      do: Logger.debug("[Nex.Env] No .env files found in: #{root}"),
      else: load(files)
    :ok
  end
  defp load(files) do
    Logger.info("[Nex.Env] Loading environment from: #{Enum.join(files, ", ")}")
    case Dotenvy.source(files) do
      {:ok, vars} ->
        System.put_env(vars)
        Logger.info("[Nex.Env] Environment loaded (#{map_size(vars)} variables)")
      {:error, reason} ->
        Logger.warning("[Nex.Env] Failed to load environment: #{inspect(reason)}")
    end
  end

  @doc ~s(Returns the environment name from Mix, MIX_ENV, or the default "prod".)
  def current_env(opts \\ []) do
    mix_env = Keyword.get_lazy(opts, :mix_env, fn -> mix_value(Mix, :env) end)
    system_env = opts[:system_env] || (&System.get_env/1)
    if mix_env, do: to_string(mix_env), else: system_env.("MIX_ENV") || "prod"
  end
  @doc "Finds the project root from the Mix build path, executable, or working directory."
  def detect_project_root(opts \\ []) do
    app_path =
      Keyword.get_lazy(opts, :mix_project_path, fn -> mix_value(Mix.Project, :app_path) end)
    progname = Keyword.get_lazy(opts, :progname, &detect_progname/0)
    cond do
      app_path -> Enum.reduce(1..4, app_path, fn _, path -> Path.dirname(path) end)
      progname -> progname |> to_string() |> Path.expand() |> Path.dirname()
      true -> File.cwd!()
    end
  end
  defp mix_value(module, function) do
    if function_exported?(module, function, 0), do: apply(module, function, [])
  end
  defp detect_progname do
    case :init.get_argument(:progname) do
      {:ok, [[progname]]} -> progname
      _ -> nil
    end
  end

  @doc "Reads the uppercase environment key or returns the supplied default."
  def get(key, default \\ nil) when is_atom(key),
    do: System.get_env(String.upcase(to_string(key))) || default
  @doc "Reads a required environment variable or raises when missing."
  def get!(key) when is_atom(key),
    do: get(key) || raise("Missing required environment variable: #{key}")
  @doc "Returns the parsed integer or the default if missing or invalid."
  def get_integer(key, default) when is_atom(key) do
    case Integer.parse(get(key, "")) do
      {n, ""} -> n
      _ -> default
    end
  end
  @doc ~s(Returns true for "true" or "1", false for other values, and the default when missing.)
  def get_boolean(key, default) when is_atom(key) do
    if value = get(key), do: value in ["true", "1"], else: default
  end
end
