if Code.ensure_loaded?(Ecto.Adapters.SQLite3) do
  defmodule NexBase.Repo.SQLite do
    use Ecto.Repo, otp_app: :nex_base, adapter: Ecto.Adapters.SQLite3
    defdelegate init(type, config), to: NexBase.Repo.Postgres
  end
end
