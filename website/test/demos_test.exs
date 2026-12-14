defmodule NexWebsite.DemosTest do
  use ExUnit.Case, async: false
  use Nex.Test
  alias NexWebsite.Pages.Examples.Slug

  test "every example is a connected page with source and a sandbox notice" do
    for slug <- ~w(counter todos blog notes chat dashboard) do
      get("/examples/#{slug}/?slug=other")
      |> assert_status(200)
      |> assert_html("data-phx-session")
      |> assert_html("Interactive sandbox")
      |> assert_html("https://github.com/gofenix/nex/tree/main/examples/#{slug}")
    end

    for path <-
          ~w(/examples/missing?slug=counter /examples/a/b /examples/chat%2Fnotes /%65xamples/other) do
      assert_status(get(path), 404)
    end
  end

  test "the counter increments and decrements" do
    s = open("counter") |> event("increment") |> event("increment") |> event("decrement")
    assert s.assigns.data.count == 1
    assert event(s, "decrement").assigns.data.count == 0
  end

  test "reminders are editable, bounded, escaped and filterable" do
    s = open("todos") |> event("add", %{"text" => "Draft"})
    s = s |> event("edit", %{"id" => "1"}) |> event("save", %{"text" => "<script>draft</script>"})
    assert html(s) =~ "&lt;script&gt;draft"
    s = event(s, "toggle", %{"id" => "1"})
    refute html(event(s, "filter", %{"filter" => "Active"})) =~ "draft"
    assert html(event(s, "filter", %{"filter" => "Completed"})) =~ "draft"
    assert event(s, "add", %{"text" => String.duplicate("a", 201)}).assigns.error
    s = Enum.reduce(1..35, s, fn _, acc -> event(acc, "add", %{"text" => "New"}) end)
    assert length(s.assigns.data.items) == 30
    assert event(s, "send_message", %{"text" => "ignored"}).assigns.data == s.assigns.data
  end

  test "feed and detail show the same Markdown posts" do
    %{"posts" => posts} = get("/api/posts") |> assert_status(200) |> assert_json()
    assert length(posts) == length(NexWebsite.DemoPosts.all())
    s = open("blog")

    for post <- posts do
      assert html(s) =~ post["title"]
      article = event(s, "read", %{"slug" => post["slug"]})
      assert html(article) =~ hd(article.assigns.data.post.paragraphs)
      assert html(event(article, "list")) =~ "View JSON feed"
    end
  end

  test "notes autosave, search and ignore edits for previously selected notes" do
    s =
      open("notes")
      |> event("new_note")
      |> event("autosave", %{"note_id" => "2", "text" => "Carrots"})

    assert html(s) =~ "Saved for this session"
    s = event(s, "select_note", %{"id" => "1"})
    s = event(s, "autosave", %{"note_id" => "2", "text" => "Late update"})
    assert html(event(s, "search", %{"search" => "CAR"})) =~ "Carrots"
    refute html(event(s, "search", %{"search" => "draft"})) =~ "Carrots"
    refute html(open("notes")) =~ "Carrots"
  end

  test "chat invites share messages across processes and rooms are isolated" do
    first = open("chat")
    invite = first.assigns.data.invite
    assert open("chat", %{"invite" => "invalid"}).assigns.data.invite != invite
    second = peer(%{"invite" => invite})
    stranger = peer(%{})
    event(first, "send_message", %{"text" => "Hello"})
    assert_receive {^second, "Hello"}
    refute_receive {^stranger, _}
    send(second, :switch)
    assert_receive {^second, :ready}
    sender = open("chat", %{"invite" => invite})
    event(sender, "send_message", %{"text" => "General only"})
    refute_receive {^second, "General only"}

    sender
    |> event("switch_room", %{"room" => "design"})
    |> event("send_message", %{"text" => "Design"})

    assert_receive {^second, "Design"}
    send(second, :stop)
    send(stranger, :stop)
  end

  test "project tasks stay scoped to the selected project" do
    s =
      open("dashboard")
      |> event("create_project", %{"text" => "Research"})
      |> event("create_task", %{"text" => "Interview"})

    assert html(s) =~ "Interview"
    s = event(s, "complete", %{"id" => "2"})
    assert html(s) =~ ~s(class="done">Interview)
    refute html(event(s, "select_project", %{"id" => "1"})) =~ "Interview"
  end

  defp open(slug, params \\ %{}) do
    socket = %Phoenix.LiveView.Socket{transport_pid: self()}
    {:ok, socket} = Slug.mount(%{}, %{"nex_query" => Map.put(params, "slug", slug)}, socket)
    socket
  end

  defp event(socket, name, params \\ %{}) do
    {:noreply, socket} = Slug.handle_event(name, params, socket)
    socket
  end

  defp html(socket) do
    Slug.render(Map.put(socket.assigns, :__changed__, nil))
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  defp peer(params) do
    parent = self()

    pid =
      spawn_link(fn ->
        socket = open("chat", params)
        send(parent, {self(), :ready})
        listen(parent, socket)
      end)

    assert_receive {^pid, :ready}
    pid
  end

  defp listen(parent, socket) do
    receive do
      :stop ->
        :ok

      :switch ->
        socket = event(socket, "switch_room", %{"room" => "design"})
        send(parent, {self(), :ready})
        listen(parent, socket)

      {:demo_message, _, _, text} = message ->
        {:noreply, socket} = Slug.handle_info(message, socket)
        if html(socket) =~ text, do: send(parent, {self(), text})
        listen(parent, socket)
    after
      5000 -> :ok
    end
  end
end
