defmodule NexBase.Repo.Postgres do
  use Ecto.Repo, otp_app: :nex_base, adapter: Ecto.Adapters.Postgres

  def init(_type, config) do
    name = config[:name]
    defaults = Application.get_env(:nex_base, :repo_config, [])
    configured = (name && Application.get_env(:nex_base, name)) || defaults
    {:ok, Keyword.merge(config, configured)}
  end
end
