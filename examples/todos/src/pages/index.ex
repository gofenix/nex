defmodule Todos.Pages.Index do
  use Nex.Page

  @filters ~w(All Active Completed)
  def mount(),
    do: %{title: "Today", filters: @filters, todos: [], editing: nil, filter: "All", form_id: 0}

  def render() do
    ~H"""
    <main class="todos">
      <header><h1>Today</h1><span class="muted" aria-live="polite">{Enum.count(@todos, &(!&1.done))} remaining</span></header>
      <form id={"new-#{@form_id}"} phx-submit="add" phx-update="ignore">
        <input name="text" aria-label="New reminder" placeholder="New reminder" maxlength="160" required />
        <button class="primary">Add</button>
      </form>
      <nav aria-label="Filter reminders">
        <button :for={filter <- @filters} phx-click="filter"
          phx-value-filter={filter} aria-pressed={to_string(@filter == filter)}>{filter}</button>
      </nav>
      <p :if={!Enum.any?(@todos, &visible?(&1, @filter))} class="empty muted">{empty(@filter)}</p>
      <ul>
        <li :for={todo <- @todos} :key={todo.id} id={"item-#{todo.id}"} hidden={!visible?(todo, @filter)}>
          <button class="check" role="checkbox" aria-checked={to_string(todo.done)}
            aria-label={"Complete " <> todo.text} phx-click="toggle" phx-value-id={todo.id}>{if todo.done, do: "✓"}</button>
          <form :if={@editing == todo.id} id={"edit-#{todo.id}"} phx-submit="save" phx-update="ignore">
            <input name="text" value={todo.text} aria-label="Edit reminder" maxlength="160" required />
            <button class="primary">Save</button>
            <button type="button" phx-click="cancel">Cancel</button>
          </form>
          <button :if={@editing != todo.id} class={["text", todo.done && "done"]} phx-click="edit"
            phx-value-id={todo.id} title="Edit reminder">{todo.text}</button>
          <button :if={@editing != todo.id} class="remove" aria-label={"Delete " <> todo.text}
            phx-click="delete" phx-value-id={todo.id}>×</button>
        </li>
      </ul>
    </main>
    """
  end

  def add(params, state) do
    with {:ok, text} <- reminder(params) do
      next = state.form_id + 1
      todo = %{id: to_string(next), text: text, done: false}
      %{todos: state.todos ++ [todo], form_id: next}
    end
  end

  def save(params, state) do
    with {:ok, text} <- reminder(params) do
      %{todos: change(state, state.editing, &%{&1 | text: text}), editing: nil}
    end
  end

  def filter(%{"filter" => filter}, _) when filter in @filters, do: %{filter: filter}
  def filter(_, _), do: %{}
  def edit(params, _), do: %{editing: params["id"]}
  def cancel(_), do: %{editing: nil}
  def toggle(params, state), do: %{todos: change(state, params["id"], &%{&1 | done: !&1.done})}
  def delete(params, state), do: %{todos: Enum.reject(state.todos, &(&1.id == params["id"]))}

  defp change(state, id, fun) do
    Enum.map(state.todos, fn todo -> if todo.id == id, do: fun.(todo), else: todo end)
  end

  defp reminder(%{"text" => value}) when is_binary(value) do
    text = String.trim(value)
    if String.length(text) in 1..160, do: {:ok, text}, else: %{}
  end

  defp reminder(_), do: %{}
  defp empty("Active"), do: "All caught up."
  defp empty("Completed"), do: "No completed reminders."
  defp empty("All"), do: "No reminders yet."
  defp visible?(todo, "Active"), do: !todo.done
  defp visible?(todo, "Completed"), do: todo.done
  defp visible?(_, "All"), do: true
end
