defmodule Todos.Pages.Index do
  use Nex.Page
  events([:toggle_todo, :delete_todo])
  import Todos.Components.Todos.Item

  def mount() do
    %{
      title: "Todo App",
      todos: [],
      form_id: 0
    }
  end

  def render() do
    ~H"""
    <div data-testid="todos-page" class="max-w-md mx-auto">
      <h1 class="text-3xl font-bold text-gray-800 mb-6">Todo List</h1>

      <form id={"todo-form-#{@form_id}"} phx-submit="create_todo" phx-update="ignore"
            data-testid="todo-form"
            class="mb-6 flex gap-2">
        <input type="text"
               name="text"
               placeholder="New task..."
               required
               data-testid="todo-input"
               class="flex-1 px-4 py-2 border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500" />
        <button type="submit"
                data-testid="todo-submit"
                class="px-4 py-2 bg-blue-500 text-white rounded-lg hover:bg-blue-600">
          add+
        </button>
      </form>

      <ul id="todo-list" data-testid="todo-list" class="space-y-2">
        <.todo_item :for={todo <- @todos} :key={todo.id} todo={todo} />
      </ul>
    </div>
    """
  end

  def create_todo(%{"text" => text}, state) when is_binary(text) do
    todo = %{id: System.unique_integer([:positive]), text: text, completed: false}
    %{todos: state.todos ++ [todo], form_id: todo.id}
  end

  def create_todo(_, _), do: %{}

  def toggle_todo(%{"id" => id}, state) do
    todos =
      Enum.map(state.todos, fn todo ->
        if to_string(todo.id) == id, do: %{todo | completed: !todo.completed}, else: todo
      end)

    %{todos: todos}
  end

  def delete_todo(%{"id" => id}, state) do
    %{todos: Enum.reject(state.todos, &(to_string(&1.id) == id))}
  end
end
