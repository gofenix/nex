defmodule Dashboard.WorkspaceTest do
  use ExUnit.Case
  use Nex.Test

  test "only the owner can read and change a project's tasks" do
    owner = signup("owner")
    guest = signup("guest")

    assert %{"projects" => [%{"id" => project_id}]} =
             get("/api/projects", from: owner) |> assert_json()

    attrs = %{project_id: project_id, title: "Review a draft"}

    assert_status(post("/api/create_task", attrs, from: owner), 403)
    post("/api/create_task", Map.put(attrs, :title, "Foreign change"), from: guest, csrf: true)
    post("/api/create_task", attrs, from: owner, csrf: true)
    board = get("/dashboard", from: owner)
    assert_html(board, "Review a draft")
    refute board.resp_body =~ "Foreign change"
    [_, task_id] = Regex.run(~r/name="task_id" value="([0-9]+)"/, board.resp_body)
    task = %{project_id: project_id, task_id: task_id}

    refute get("/dashboard?project=#{project_id}", from: guest).resp_body =~ "Review a draft"
    refute get("/api/projects", from: guest).resp_body =~ "owner"
    post("/api/complete_task", task, from: guest, csrf: true)
    post("/api/archive_project", %{project_id: project_id}, from: guest, csrf: true)
    assert_html(get("/dashboard", from: owner), "0/1 complete")
    post("/api/complete_task", task, from: owner, csrf: true)
    assert_html(get("/dashboard", from: owner), "1/1 complete")

    post("/api/archive_project", %{project_id: project_id}, from: owner, csrf: true)
    assert %{"projects" => []} = get("/api/projects", from: owner) |> assert_json()
    post("/api/create_task", attrs, from: owner, csrf: true)
    assert_html(get("/dashboard", from: owner), "Project or task unavailable.")
  end

  test "settings update the current account and logout revokes access" do
    session = signup("alex")
    assert_status(get("/api/projects"), 401)
    assert_redirect(get("/settings"), "/login")
    assert_status(post("/api/update_profile", %{name: "Eve"}, from: session), 403)
    assert_html(get("/settings", from: session), "alex")
    post("/api/update_profile", %{name: "Jamie"}, from: session, csrf: true)
    assert_html(get("/settings", from: session), "Jamie")
    post("/api/logout", %{}, from: session, csrf: true)
    assert_status(get("/api/projects", from: session), 401)
  end

  defp signup(name) do
    post("/api/signup", %{name: name, email: "#{name}@example.com", password: "eight letters"},
      csrf: true
    )
    |> assert_redirect("/dashboard")
  end
end
