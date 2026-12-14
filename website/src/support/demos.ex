defmodule NexWebsite.Demos do
  @moduledoc false
  alias NexWebsite.DemoPosts
  alias Phoenix.PubSub

  def init("counter"), do: %{count: 0}
  def init("todos"), do: %{items: [], editing: nil, filter: "All", seq: 0}
  def init("blog"), do: %{posts: DemoPosts.all(), post: nil}

  def init("notes"),
    do: %{notes: [%{id: "1", text: "First draft"}], selected: "1", search: "", saved: false}

  def init("chat"),
    do: %{
      room: "general",
      messages: [],
      seq: 0,
      last: nil,
      guest: "Guest #{System.unique_integer([:positive])}"
    }

  def init("dashboard"),
    do: %{projects: [%{id: "1", name: "Launch", tasks: []}], selected: "1", seq: 0}

  def invite(token) do
    case Phoenix.Token.verify(Nex.Endpoint, "demo-invite", token, max_age: 3600) do
      {:ok, _} -> token
      _ -> Phoenix.Token.sign(Nex.Endpoint, "demo-invite", :crypto.strong_rand_bytes(24))
    end
  end

  def subscribe(s), do: PubSub.subscribe(Nex.PubSub, topic(s))
  defp topic(s), do: "website:chat:" <> s.invite <> ":" <> s.room

  def event("counter", "increment", _, s), do: %{count: s.count + 1}
  def event("counter", "decrement", _, s), do: %{count: s.count - 1}

  def event("todos", "add", %{"text" => value}, s) when length(s.items) < 30 do
    with_text(value, fn text ->
      item = %{text: text, id: to_string(s.seq + 1), done: false}
      %{items: [item | s.items], seq: s.seq + 1, filter: "All"}
    end)
  end

  def event("todos", "toggle", %{"id" => id}, s),
    do: %{items: update(s.items, id, &%{&1 | done: not &1.done}), editing: nil}

  def event("todos", "edit", %{"id" => id}, s) do
    if find(s.items, id), do: %{editing: id}, else: %{}
  end

  def event("todos", "cancel", _, _), do: %{editing: nil}

  def event("todos", "save", %{"text" => value}, s) do
    with_text(value, fn text ->
      %{items: update(s.items, s.editing, &%{&1 | text: text}), editing: nil}
    end)
  end

  def event("todos", "filter", %{"filter" => value}, _)
      when value in ["All", "Active", "Completed"],
      do: %{filter: value, editing: nil}

  def event("blog", "read", %{"slug" => slug}, s),
    do: %{post: Enum.find(s.posts, &(&1.slug == slug))}

  def event("blog", "list", _, _), do: %{post: nil}

  def event("notes", "search", %{"search" => q}, _) when is_binary(q) and byte_size(q) <= 320,
    do: %{search: q}

  def event("notes", "new_note", _, s) when length(s.notes) < 12 do
    id = to_string(length(s.notes) + 1)
    %{notes: [%{id: id, text: ""} | s.notes], selected: id, saved: false, search: ""}
  end

  def event("notes", "select_note", %{"id" => id}, s) do
    if find(s.notes, id), do: %{selected: id, saved: false}, else: %{}
  end

  def event("notes", "autosave", %{"text" => text, "note_id" => id}, %{selected: id} = s)
      when is_binary(text) and byte_size(text) <= 8000 do
    if String.length(text) <= 2000,
      do: %{notes: update(s.notes, id, &%{&1 | text: text}), saved: true},
      else: %{}
  end

  def event("chat", "switch_room", %{"room" => room}, s)
      when room in ["general", "design"] and room != s.room do
    PubSub.unsubscribe(Nex.PubSub, topic(s))
    subscribe(%{s | room: room})
    %{room: room, messages: []}
  end

  def event("chat", "send_message", %{"text" => value}, s) do
    now = System.monotonic_time(:millisecond)

    if s.last && now - s.last < 500 do
      %{error: "Wait a moment before sending another message."}
    else
      with_text(value, fn text ->
        PubSub.broadcast(Nex.PubSub, topic(s), {:demo_message, s.room, s.guest, text})
        %{seq: s.seq + 1, last: now}
      end)
    end
  end

  def event("dashboard", "create_project", %{"text" => value}, s) when length(s.projects) < 12 do
    with_text(value, fn text ->
      project = %{id: to_string(length(s.projects) + 1), name: text, tasks: []}
      %{projects: [project | s.projects], selected: project.id, seq: s.seq + 1}
    end)
  end

  def event("dashboard", "select_project", %{"id" => id}, s) do
    if find(s.projects, id), do: %{selected: id}, else: %{}
  end

  def event("dashboard", "create_task", %{"text" => value}, s) do
    with_text(value, fn text ->
      project = find(s.projects, s.selected)

      if length(project.tasks) < 30 do
        task = %{id: to_string(s.seq + 1), text: text, done: false}

        %{
          projects: update(s.projects, s.selected, &%{&1 | tasks: [task | &1.tasks]}),
          seq: s.seq + 1
        }
      else
        %{error: "This sandbox supports 30 tasks per project."}
      end
    end)
  end

  def event("dashboard", "complete", %{"id" => id}, s) do
    %{
      projects:
        update(s.projects, s.selected, fn project ->
          %{project | tasks: update(project.tasks, id, &%{&1 | done: true})}
        end)
    }
  end

  def event(_, _, _, _), do: %{}

  def find(items, id), do: Enum.find(items, &(&1.id == id))

  defp update(items, id, fun),
    do: Enum.map(items, fn item -> if item.id == id, do: fun.(item), else: item end)

  defp with_text(value, fun) do
    if is_binary(value) and byte_size(value) <= 800 and
         String.length(String.trim(value)) in 1..200,
       do: fun.(String.trim(value)),
       else: %{error: "Enter 1 to 200 characters."}
  end
end
