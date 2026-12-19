defmodule Nex.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    Supervisor.start_link([{Nex.RateLimit.Owner, :nex_rate_limit}], strategy: :one_for_one)
  end
end
