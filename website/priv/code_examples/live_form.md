```elixir
defmodule MyApp.Pages.Tasks do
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
