defmodule Notes.E2ETest do
  use NexExamplesTestSupport.Case, port: 48712
  alias NexExamplesTestSupport.Live

  def example_env(_config) do
    dir = Path.join(System.tmp_dir!(), "notes-#{Nex.Utils.generate_hex(12)}")
    on_exit(fn -> File.rm_rf!(dir) end)
    [{"MIX_ENV", "dev"}, {"NOTES_DB", Path.join(dir, "notes.sqlite3")}]
  end

  test "create, edit, search, navigate and delete over real sockets", %{
    client: client,
    example_config: config
  } do
    {home, jar} = HTTP.get(client, "/")
    assert_status(home, 200)
    assert home.body =~ "No notes yet"
    live = Live.join(config, home.body, jar)
    first = redirect_event(live, "create")
    assert first =~ ~r|^/notes/\d+$|

    {page, jar} = HTTP.get(client, first)
    live = Live.join(config, page.body, jar)
    assert page.body =~ "Saved"

    assert Live.event(
             live,
             "save",
             URI.encode_query(title: "A draft", body: "Field study"),
             "form"
           )

    diff = Live.event(live, "search", "search=missing", "form")
    assert Jason.encode!(diff) =~ "No matching notes"
    assert Live.event(live, "search", "search=study", "form") |> Jason.encode!() =~ "A draft"
    second = redirect_event(live, "create")
    refute second == first

    {page, jar} = HTTP.get(client, second)
    live = Live.join(config, page.body, jar)
    # Send both events before receiving the save acknowledgement.
    push(live, "save", URI.encode_query(title: "New draft", body: "Autosaved"), "form")
    push(live, "open", %{"id" => Path.basename(first)}, "click")
    assert %{"diff" => _} = reply()
    assert %{"redirect" => %{"to" => ^first}} = reply()
    close(live)

    {page, _} = HTTP.get(client, second)
    assert first_attr(page.body, "input[name=title]", "value") == "New draft"
    assert page.body =~ "Autosaved"
    {page, jar} = HTTP.get(client, first)
    assert first_attr(page.body, "input[name=title]", "value") == "A draft"
    assert page.body =~ "Field study"
    stale = Live.join(config, page.body, jar)
    live = Live.join(config, page.body, jar)
    assert Live.event(live, "confirm_delete", %{}) in [nil, %{}]
    assert Live.event(live, "delete", %{}) |> Jason.encode!() =~ "Confirm delete"
    assert Live.event(live, "cancel_delete", %{}) |> Jason.encode!() =~ "Delete"
    {unchanged, _} = HTTP.get(client, first)
    assert unchanged.body =~ "Field study"
    assert Live.event(live, "delete", %{})
    assert redirect_event(live, "confirm_delete") == "/"
    diff = Live.event(stale, "save", URI.encode_query(title: "Stale", body: "Old draft"), "form")
    assert Jason.encode!(diff) =~ "Note deleted"

    assert Live.event(stale, "search", "search=study", "form") |> Jason.encode!() =~
             "No matching notes"

    close(stale)
    {page, _} = HTTP.get(client, first)
    assert page.body =~ "Note not found"
    refute page.body =~ "Field study"
  end

  defp redirect_event(live, name) do
    push(live, name, %{}, "click")
    %{"redirect" => %{"to" => to}} = reply()
    close(live)
    to
  end

  defp push({socket, topic}, name, value, type) do
    payload = %{type: type, event: name, value: value}
    ref = to_string(System.unique_integer([:positive, :monotonic]) + 1)
    WebSocketClient.send_text(socket, Jason.encode!(["1", ref, topic, "event", payload]))
  end

  defp reply do
    assert_receive {:ws_text, frame}, 5000

    case Jason.decode!(frame) do
      ["1", nil, _, "diff", _] -> reply()
      ["1", _, _, "phx_reply", %{"status" => "ok", "response" => response}] -> response
    end
  end

  defp close({socket, _}) do
    WebSocketClient.close(socket)
    assert_receive {:ws_disconnected, _}, 5000
    flush_frames()
  end

  defp flush_frames do
    receive do
      {:ws_text, _} -> flush_frames()
    after
      0 -> :ok
    end
  end
end
