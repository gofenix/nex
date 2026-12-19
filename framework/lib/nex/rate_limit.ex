defmodule Nex.RateLimit do
  @moduledoc """
  Node-local, fixed-window rate limiting. Each window starts at a multiple
  of its duration in Unix seconds. Requests on opposite sides of a boundary
  use separate counters even if only a second apart. Counters are in memory
  and reset when the owning process restarts.
  """

  @table :nex_rate_limit
  @doc "Checks and increments the counter for the given key. Returns `:ok` if within limit, `{:error, :rate_limited}` otherwise."
  def check(key, opts \\ []) do
    {max, window, prefix} = options(opts, "default")
    ensure_table()
    if :erlang.phash2({key, System.system_time(:millisecond)}) < 100, do: cleanup_expired()
    admit(bucket_key(prefix, key, window), max)
  end

  defp admit({_, _, window, bucket} = id, max) do
    count = :ets.update_counter(@table, id, {2, 1}, {id, 0, (bucket + 1) * window})
    if count <= max, do: :ok, else: {:error, :rate_limited}
  end

  @doc "Returns the current request count for a key in the current window."
  def count(key, opts \\ []) do
    {_max, window, prefix} = options(opts, "default")
    ensure_table()

    case :ets.lookup(@table, bucket_key(prefix, key, window)) do
      [{_, count, _}] -> count
      [] -> 0
    end
  end

  @doc "Resets the counter for a key in the current window."
  def reset(key, opts \\ []) do
    {_max, window, prefix} = options(opts, "default")
    ensure_table()
    :ets.delete(@table, bucket_key(prefix, key, window))
    :ok
  end

  defp bucket_key(prefix, key, window),
    do: {prefix, key, window, div(System.system_time(:second), window)}

  @doc false
  def ensure_table do
    if :ets.whereis(@table) == :undefined do
      {:ok, _} = Application.ensure_all_started(:nex_core)
      await_table(50)
    end

    @table
  end

  # An already running application can be restarting its ETS owner.
  defp await_table(retries) do
    case :ets.whereis(@table) do
      :undefined when retries > 0 ->
        Process.sleep(2)
        await_table(retries - 1)

      :undefined ->
        raise "Nex rate limit table unavailable"

      _ ->
        :ok
    end
  end

  @doc false
  def options(opts, default_prefix) do
    global = Nex.Config.rate_limit()
    max = Keyword.get(opts, :max, Keyword.get(global, :max, 100))
    window = Keyword.get(opts, :window, Keyword.get(global, :window, 60))
    prefix = Keyword.get(opts, :key_prefix, default_prefix)
    {max, window, prefix}
  end

  defp cleanup_expired do
    :ets.select_delete(@table, [
      {{:_, :_, :"$1"}, [{:"=<", :"$1", System.system_time(:second)}], [true]}
    ])
  end
end

defmodule Nex.RateLimit.Plug do
  @moduledoc "Plug middleware that applies rate limiting based on client IP."

  import Plug.Conn
  def init(opts), do: opts

  def call(conn, opts) do
    ip = client_ip(conn)
    {max, window, prefix} = Nex.RateLimit.options(opts, "rate_limit")
    limits = [max: max, window: window, key_prefix: prefix]
    conn = put_resp_header(conn, "x-ratelimit-limit", to_string(max))

    case Nex.RateLimit.check(ip, limits) do
      :ok ->
        remaining = max(0, max - Nex.RateLimit.count(ip, limits))
        put_resp_header(conn, "x-ratelimit-remaining", to_string(remaining))

      {:error, :rate_limited} ->
        conn
        |> put_resp_content_type("application/json")
        |> put_resp_header("x-ratelimit-remaining", "0")
        |> send_resp(429, Jason.encode!(%{error: "Too Many Requests", retry_after: window}))
        |> halt()
    end
  end

  defp client_ip(conn) do
    # Honor forwarded addresses only when the deployment trusts its proxy.
    forwarded =
      if Keyword.get(Nex.Config.rate_limit(), :trust_x_forwarded_for, false),
        do: get_req_header(conn, "x-forwarded-for"),
        else: []

    case forwarded do
      [ip | _] -> ip |> String.split(",") |> hd() |> String.trim()
      [] -> conn.remote_ip |> :inet.ntoa() |> to_string()
    end
  end
end

defmodule Nex.RateLimit.Owner do
  @moduledoc false
  use GenServer

  def start_link(table), do: GenServer.start_link(__MODULE__, table)

  @impl true
  def init(table), do: {:ok, :ets.new(table, [:named_table, :public, :set])}
end
