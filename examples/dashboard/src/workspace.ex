defmodule Dashboard.Workspace do
  @plans ["starter", "growth", "scale"]

  def list_projects(user_id) do
    with {:ok, id} <- parse_id(user_id) do
      NexBase.from("projects")
      |> NexBase.eq(:user_id, id)
      |> NexBase.is(:archived_at, nil)
      |> NexBase.order(:id, :desc)
      |> NexBase.run()
    end
  end

  def create_project(user_id, attrs) do
    with {:ok, id} <- parse_id(user_id),
         {:ok, name} <- validate_name(attrs["name"]) do
      NexBase.from("projects")
      |> NexBase.insert(%{
        user_id: id,
        name: name,
        plan: normalize_plan(attrs["plan"]),
        status: "active",
        inserted_at: timestamp(),
        updated_at: timestamp(),
        archived_at: nil
      })
      |> NexBase.run()
    end
  end

  def archive_project(user_id, project_id) do
    with {:ok, user_id} <- parse_id(user_id),
         {:ok, project_id} <- parse_id(project_id) do
      NexBase.from("projects")
      |> NexBase.eq(:id, project_id)
      |> NexBase.eq(:user_id, user_id)
      |> NexBase.update(%{status: "archived", archived_at: timestamp(), updated_at: timestamp()})
      |> NexBase.run()
    end
  end

  def list_tasks(user_id, project_id) do
    NexBase.sql(
      """
      SELECT t.id, t.title, t.completed FROM tasks t
      JOIN projects p ON t.project_id = p.id
      WHERE p.user_id = $1 AND p.id = $2 AND p.archived_at IS NULL
      ORDER BY t.completed, t.id DESC
      """,
      [user_id, project_id]
    )
  end

  def create_task(user_id, attrs) do
    with {:ok, project_id} <- parse_id(attrs["project_id"]),
         title when is_binary(title) <- attrs["title"],
         title = String.trim(title),
         true <- String.length(title) in 1..200 do
      task_change(
        """
        INSERT INTO tasks (title, project_id)
        SELECT $1, id FROM projects WHERE user_id = $2 AND id = $3 AND archived_at IS NULL
        """,
        [title, user_id, project_id],
        project_id
      )
    else
      _ -> {:error, "Choose a project and enter a task of up to 200 characters."}
    end
  end

  def complete_task(user_id, attrs) do
    with {:ok, project_id} <- parse_id(attrs["project_id"]),
         {:ok, task_id} <- parse_id(attrs["task_id"]) do
      task_change(
        """
        UPDATE tasks SET completed = 1 WHERE id = $1 AND project_id IN (
          SELECT id FROM projects WHERE user_id = $2 AND id = $3 AND archived_at IS NULL
        )
        """,
        [task_id, user_id, project_id],
        project_id
      )
    end
  end

  defp task_change(sql, params, project_id) do
    case NexBase.query(sql, params) do
      {:ok, %{num_rows: 1}} -> {:ok, project_id}
      {:ok, _} -> {:error, "Project or task unavailable."}
      {:error, _} -> {:error, "Unable to save the task."}
    end
  end

  defp validate_name(name) when not is_binary(name), do: {:error, "Project name is required."}

  defp validate_name(name) do
    cleaned = name |> to_string() |> String.trim()

    cond do
      cleaned == "" -> {:error, "Project name is required."}
      String.length(cleaned) < 2 -> {:error, "Project name must be at least 2 characters."}
      true -> {:ok, cleaned}
    end
  end

  defp normalize_plan(plan) when is_binary(plan) do
    normalized = plan |> String.trim() |> String.downcase()
    if normalized in @plans, do: normalized, else: "starter"
  end

  defp normalize_plan(_), do: "starter"

  defp parse_id(value) when is_integer(value) and value in 1..9_223_372_036_854_775_807,
    do: {:ok, value}

  defp parse_id(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} when id > 0 and id <= 9_223_372_036_854_775_807 -> {:ok, id}
      _ -> {:error, "Invalid identifier."}
    end
  end

  defp parse_id(_value), do: {:error, "Invalid identifier."}

  defp timestamp, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
