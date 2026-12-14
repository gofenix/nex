defmodule Notes.Library do
  @moduledoc "A single-user SQLite notebook."

  def prepare do
    NexBase.query!("""
    CREATE TABLE IF NOT EXISTS notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL DEFAULT '',
      body TEXT NOT NULL DEFAULT '',
      edited INTEGER NOT NULL
    )
    """)
  end

  def create do
    [[id]] = NexBase.query!("INSERT INTO notes (edited) VALUES (?) RETURNING id", [now()]).rows
    id
  end

  def list(search) do
    sql = """
    SELECT id, title, substr(body, 1, 100) FROM notes
    WHERE instr(lower(title || char(10) || body), lower(?)) > 0
    ORDER BY edited DESC, id DESC
    """

    for [id, title, preview] <- NexBase.query!(sql, [search]).rows,
        do: %{id: id, title: title, preview: preview}
  end

  def find(id) do
    case NexBase.query!("SELECT id, title, body FROM notes WHERE id = ?", [id]).rows do
      [[id, title, body]] -> %{id: id, title: title, body: body}
      [] -> nil
    end
  end

  def save(id, title, body) do
    sql = "UPDATE notes SET title = ?, body = ?, edited = ? WHERE id = ?"
    NexBase.query!(sql, [title, body, now(), id]).num_rows == 1
  end

  def delete(id), do: NexBase.query!("DELETE FROM notes WHERE id = ?", [id])

  defp now, do: System.system_time(:microsecond)
end
