# Preview and submit a task

Create `src/pages/tasks.ex` in the counter project. Open `/tasks` and type a title to preview it. Press Add to prepend it to the list.

```elixir
defmodule Counter.Pages.Tasks do
  use Nex.Page

  def mount(), do: %{todos: [], draft: ""}

  def render() do
    ~H"""
    <div>
      <form phx-change="preview" phx-submit="add_todo">
        <input name="title" value={@draft} aria-label="Task" />
        <button>Add</button>
      </form>
      <p>Preview: {@draft}</p>
      <ul><li :for={todo <- @todos}>{todo}</li></ul>
    </div>
    """
  end

  def preview(%{"title" => title}, _state), do: %{draft: title}

  def add_todo(%{"title" => title}, state) do
    case String.trim(title) do
      "" -> %{draft: ""}
      todo -> %{todos: [todo | state.todos], draft: ""}
    end
  end
end
```

The input name becomes the string key `"title"`. Both handlers receive the form parameters first and page state second. Preview changes only the draft, preserving existing tasks. Submitting a blank title clears the draft without inserting an empty task.

Try adding two tasks and then editing a third. The previous tasks should remain visible. Reload to see why [state lifetime](/docs/tutorial_04_state) matters.

For multiple forms, give each a separate `phx-submit` event. Each handler receives the fields for the submitted form. Keep separate keys for independent drafts. Try [Todos](/examples/todos) to see creation, toggling and deletion.

For a browser POST that navigates to another page, see [native SSR forms](/docs/core_action_guide).
