defmodule Nex.Supervisor do
  @moduledoc "Framework-level supervision tree responsible for managing Nex framework's core processes."

  use Supervisor

  def start_link(opts \\ []) do
    Nex.Config.configure(opts)
    Supervisor.start_link(__MODULE__, :ok, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    if Nex.Config.state_node() == :mnesia, do: Nex.ReplicatedState.validate!()
    Nex.RateLimit.ensure_table()
    Nex.StateTable.ensure(:nex_static_cache)
    if Nex.StateTable.local?(), do: Nex.Session.ensure_table()

    unless Application.get_env(:nex_core, Nex.Endpoint) do
      Application.put_env(:nex_core, Nex.Endpoint, [])
    end

    children = [
      {Phoenix.PubSub, name: Nex.PubSub},
      {Nex.Endpoint, Nex.Endpoint.options()},
      Nex.Store,
      Nex.SessionCleaner,
      Nex.Reloader
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
