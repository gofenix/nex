defmodule Nex.Server do
  @moduledoc """
  Supervises Nex and its HTTP listener in an OTP release.

  Pass Nex configuration such as `:app_module` and `:plugs` alongside
  optional `:host` and `:port` overrides for HOST and PORT.
  """
  use Supervisor

  def start_link(opts), do: Supervisor.start_link(__MODULE__, opts)

  @impl true
  def init(opts) do
    {http, config} = Keyword.split(opts, [:host, :port])

    children = [
      {Nex.Supervisor, Keyword.put_new(config, :env, :prod)},
      {Bandit, listener_options(http, :prod)}
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end

  @doc false
  def listener_options(opts, env) do
    host = opts[:host] || Nex.Env.get(:HOST, if(env == :dev, do: "localhost", else: "0.0.0.0"))
    port = opts[:port] || Nex.Env.get_integer(:PORT, 4000)

    [
      plug: Nex.Endpoint,
      ip: parse_host(host),
      port: port,
      thousand_island_options: [read_timeout: 300_000]
    ]
  end

  defp parse_host("localhost"), do: {127, 0, 0, 1}

  defp parse_host(host) do
    case :inet.parse_strict_address(String.to_charlist(host)) do
      {:ok, ip} ->
        ip

      {:error, _} ->
        raise ArgumentError,
              "Invalid host #{inspect(host)}. Expected localhost or an IPv4 or IPv6 address."
    end
  end
end
