# Choose how long state lasts

Return to the [task form](/docs/tutorial_03_forms). Type a draft, add a task, then reload. A new mount returns an empty list. To keep tasks after a reload, persist them in a database and read them in mount.

The [Todos](/examples/todos) and [Notes](/examples/notes) online demos both keep temporary state. For a persistence test, run the project in `examples/notes`. Edit a note, wait for the saved status and reload the same address. The local app reads the saved record from SQLite.

## Inspect a patch

```elixir
state = Counter.Pages.Tasks.mount()
patch = Counter.Pages.Tasks.add_todo(%{"title" => "Read"}, state)
state = Map.merge(state, patch)
Map.merge(state, Counter.Pages.Tasks.preview(%{"title" => "Write"}, state))
# %{todos: ["Read"], draft: "Write"}
```

Nex performs this merge for each event. A preview only changes the draft. The task list stays intact.

Use [Nex.Store and Nex.Session](/docs/core_state_guide) for temporary HTTP state. For durable records, see [NexBase](/docs/database_guide).
