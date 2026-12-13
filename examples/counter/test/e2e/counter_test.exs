defmodule Counter.E2ETest do
  use Counter.ExampleCase
  alias NexExamplesTestSupport.Live

  test "increments, decrements, and resets the counter", %{client: client, example_config: config} do
    {home, jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    assert_has_test_id(home.body, "counter-page")
    assert_test_id_text(home.body, "counter-value", "0")

    live = Live.join(config, home.body, jar)

    for {event, expected} <- [
          {"increment", "1"},
          {"decrement", "0"},
          {"increment", "1"},
          {"increment", "2"},
          {"reset", "0"}
        ] do
      assert Live.event(live, event, %{})["0"] == expected
    end

    assert Live.event(live, "decrement", %{}) in [nil, %{}]
    WebSocketClient.close(elem(live, 0))
  end
end
