defmodule Dashboard.Data do
  @default_database_url "sqlite://db/dashboard_dev.db"

  def ensure_database_dir! do
    url = Nex.Env.get(:database_url, @default_database_url)

    if String.starts_with?(url, "sqlite") do
      url |> sqlite_path() |> Path.dirname() |> File.mkdir_p!()
    end
  end

  def ensure_schema! do
    {id, user_id, timestamp} =
      case NexBase.adapter() do
        :sqlite -> {"INTEGER PRIMARY KEY AUTOINCREMENT", "INTEGER", "TEXT"}
        :postgres -> {"BIGSERIAL PRIMARY KEY", "BIGINT", "TIMESTAMPTZ"}
      end

    statements = [
      """
      CREATE TABLE IF NOT EXISTS users (
        id #{id},
        name TEXT NOT NULL,
        email TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        inserted_at #{timestamp} NOT NULL,
        updated_at #{timestamp} NOT NULL
      )
      """,
      "CREATE UNIQUE INDEX IF NOT EXISTS users_email_idx ON users (email)",
      """
      CREATE TABLE IF NOT EXISTS projects (
        id #{id},
        user_id #{user_id} NOT NULL REFERENCES users(id),
        name TEXT NOT NULL,
        plan TEXT NOT NULL,
        status TEXT NOT NULL,
        inserted_at #{timestamp} NOT NULL,
        updated_at #{timestamp} NOT NULL,
        archived_at #{timestamp}
      )
      """,
      "CREATE INDEX IF NOT EXISTS projects_user_id_idx ON projects (user_id)",
      """
      CREATE TABLE IF NOT EXISTS tasks (
        id #{id},
        project_id #{user_id} NOT NULL REFERENCES projects(id),
        title TEXT NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0
      )
      """,
      "CREATE INDEX IF NOT EXISTS tasks_project_id_idx ON tasks (project_id)"
    ]

    Enum.each(statements, &NexBase.query!(&1, []))
  end

  defp sqlite_path("sqlite:///" <> path), do: "/" <> path
  defp sqlite_path("sqlite://" <> path), do: path
  defp sqlite_path(path), do: path
end
