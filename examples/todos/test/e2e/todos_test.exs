defmodule Todos.E2ETest do
  use Todos.ExampleCase
  alias NexExamplesTestSupport.Live

  test "adds, edits, filters, completes and deletes reminders", %{
    client: client,
    example_config: config
  } do
    {home, jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    assert home.body =~ "No reminders yet."
    assert first_attr(home.body, "#new-0", "phx-update") == "ignore"

    live = Live.join(config, home.body, jar)
    created = Live.event(live, "add", "text=Ship", "form")
    assert inspect(created) =~ "Ship"
    id = %{"id" => "1"}
    assert inspect(Live.event(live, "edit", id)) =~ "Cancel"
    assert inspect(Live.event(live, "cancel", %{})) =~ "Ship"
    Live.event(live, "edit", id)
    assert inspect(Live.event(live, "save", "text=Deploy", "form")) =~ "Deploy"
    assert inspect(Live.event(live, "toggle", id)) =~ "✓"
    assert inspect(Live.event(live, "filter", %{"filter" => "Active"})) =~ "All caught up."
    Live.event(live, "filter", %{"filter" => "Completed"})
    assert inspect(Live.event(live, "delete", id)) =~ "No completed reminders."
    WebSocketClient.close(elem(live, 0))
  end
end
