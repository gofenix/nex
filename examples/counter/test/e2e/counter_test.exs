defmodule Counter.E2ETest do
  use Counter.ExampleCase
  alias NexExamplesTestSupport.Live

  test "one connection counts in both directions", %{client: client, example_config: config} do
    {home, jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    assert home.body =~ ~s(<output aria-live="polite">0</output>)
    live = Live.join(config, home.body, jar)
    assert Live.event(live, "increment", %{})["0"] == "1"
    assert Live.event(live, "increment", %{})["0"] == "2"
    assert Live.event(live, "decrement", %{})["0"] == "1"
    assert Live.event(live, "decrement", %{})["0"] == "0"
    assert Live.event(live, "decrement", %{})["0"] == "-1"
    WebSocketClient.close(elem(live, 0))
  end
end
