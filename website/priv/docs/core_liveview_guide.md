# LiveView pages

Use `Nex.Page` for interactive pages under `src/pages/`. Nex routes the file and supplies the LiveView endpoint and client scripts automatically. Keep deployment settings in `.env`.

- Return a map from `mount()` or `mount(req)`. Use `req.query` for path and query parameters.
- Write `def render()` with implicit HEEx assigns such as `{@count}`.
- Literal `phx-click`, `phx-change` and `phx-submit` names in the page template register events. For events emitted by external components, declare `events [:increment]` in the page module.
- Implement `increment(state)` or `add_todo(params, state)`. Return a map containing only changed keys. Nex merges the patch into page state and LiveView updates the rendered HTML. Event names never create HTTP routes.

Use `Nex` for native SSR, static generation, incremental static regeneration (ISR), components and APIs. Only plain SSR pages expose native HTTP form handlers.

## A counter at /

```elixir
defmodule MyApp.Pages.Index do
  use Nex.Page

  def mount(), do: %{count: 0}

  def render() do
    ~H"""
    <button phx-click="increment">Count: {@count}</button>
    """
  end

  def increment(state), do: %{count: state.count + 1}
end
```

## A form at /tasks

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

Treat event parameters as user input. Validate submitted values and authorize writes on the server. See [Components](/docs/adv_component_guide) for event registration across modules.

## Mounting and navigation

Mount normally runs twice, first for the HTTP response and again when LiveView connects. It can run again after a reconnect. Keep writes in event handlers. Nex constructs a GET request for `mount(req)` using only `req.path` and `req.query` from the original URL, including route parameters.

Nex mounts LiveViews outside Phoenix.Router. Use ordinary links or HTTP redirects for navigation. Router-dependent features such as `handle_params/3` and `push_patch/2` are unavailable.

Middleware runs on HTTP requests. LiveView events arrive over the existing connection, so check the current user's permissions in every sensitive event handler. Use an HTTP endpoint for changes to cookies, including login and logout.
