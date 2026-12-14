defmodule Dashboard.Application do
  use Application

  @impl true
  def start(_type, _args) do
    release? = System.get_env("RELEASE_NAME") == "dashboard"
    opts = [strategy: :one_for_one, name: Dashboard.Supervisor]

    unless release?, do: Nex.Env.init()
    Nex.Config.configure(plugs: [Dashboard.Plugs.RequireAuth])
    conn = NexBase.init(database_options())
    children = [{NexBase.Repo, conn}]

    with {:ok, pid} = started <- Supervisor.start_link(children, opts) do
      Dashboard.Data.ensure_schema!()

      # Mix tasks own the listener outside the release.
      if release? do
        {:ok, _} = Supervisor.start_child(pid, {Nex.Server, app_module: Dashboard})
      end

      started
    end
  end

  if Mix.env() == :test do
    defp database_options, do: [url: "sqlite::memory:", pool_size: 1]
  else
    defp database_options do
      Dashboard.Data.ensure_database_dir!()

      [
        url: Nex.Env.get(:database_url, "sqlite://db/dashboard_dev.db"),
        ssl: Nex.Env.get_boolean(:database_ssl, false),
        prepare: :unnamed
      ]
    end
  end
end
