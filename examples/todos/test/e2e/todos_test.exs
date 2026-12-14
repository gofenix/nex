defmodule Todos.E2ETest do
  use Todos.ExampleCase
  alias NexExamplesTestSupport.Live

  test "creates, toggles, and deletes todos", %{client: client, example_config: config} do
    {home, jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    assert_has_test_id(home.body, "todos-page")
    assert first_attr(home.body, "#todo-form-0", "phx-update") == "ignore"

    live = Live.join(config, home.body, jar)
    created = Live.event(live, "create_todo", URI.encode_query(%{"text" => "Ship E2E"}), "form")
    id = created["0"]
    assert inspect(created) =~ "Ship E2E"
    assert is_binary(id) and id != ""
    toggled = Live.event(live, "toggle_todo", %{"id" => id})
    assert inspect(toggled) =~ "line-through"
    refute Map.has_key?(toggled, "0")
    deleted = Live.event(live, "delete_todo", %{"id" => id})
    assert deleted["1"]["k"]["kc"] == 0
    refute Map.has_key?(deleted, "0")
    refute inspect(deleted) =~ "Ship E2E"
    WebSocketClient.close(elem(live, 0))
  end
end
