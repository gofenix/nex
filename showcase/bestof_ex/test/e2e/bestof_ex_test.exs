defmodule BestofEx.E2ETest do
  use BestofEx.ExampleCase

  test "renders the main pages and resolves project and tag details", %{client: client} do
    {home, _jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    assert_has_test_id(home.body, "bestof-ex-page")
    assert home.body =~ "Phoenix Live Dashboard"

    {trending, _jar} = HTTP.get(client, "/trending")
    assert_status(trending, 200)
    assert_has_test_id(trending.body, "bestof-ex-trending-page")

    {projects, _jar} = HTTP.get(client, "/projects?tag=dashboard&q=Phoenix")
    assert_status(projects, 200)
    assert projects.body =~ "Phoenix Live Dashboard"

    {filtered, _jar} = HTTP.get(client, "/projects?tag=dashboard&q=missing")
    assert_status(filtered, 200)
    assert filtered.body =~ "No projects found."

    {project, _jar} = HTTP.get(client, "/projects/1?id=999")
    assert_status(project, 200)
    assert project.body =~ "Real-time dashboards for Phoenix applications."

    {tag, _jar} = HTTP.get(client, "/tags/dashboard?slug=missing")
    assert_status(tag, 200)
    assert tag.body =~ "Phoenix Live Dashboard"

    {missing_project, _jar} = HTTP.get(client, "/projects/999")
    assert_status(missing_project, 404)

    {missing_tag, _jar} = HTTP.get(client, "/tags/missing")
    assert_status(missing_tag, 404)
  end
end
