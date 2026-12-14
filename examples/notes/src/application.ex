defmodule Notes.Application do
  use Application

  @impl true
  def start(_type, args) do
    path =
      if args[:env] == :test,
        do: ":memory:",
        else: System.get_env("NOTES_DB", "data/notes.sqlite3")

    File.mkdir_p!(Path.dirname(path))
    url = if path == ":memory:", do: "sqlite::memory:", else: "sqlite://" <> path
    conn = NexBase.init(url: url, pool_size: 1)
    # Keep private note text out of Ecto query logs.
    Application.put_env(:nex_base, conn.name, Keyword.put(conn.repo_config, :log, false))
    {:ok, pid} = Supervisor.start_link([{NexBase.Repo, conn}], strategy: :one_for_one)
    Notes.Library.prepare()
    {:ok, pid}
  end
end
