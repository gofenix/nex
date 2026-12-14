# Handle a click with LiveView

In the [counter project](/examples/counter), replace `src/pages/index.ex` with this example. In other projects, change `Counter` to your application module.

```elixir
defmodule Counter.Pages.Index do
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

Open `/` in two tabs. Click twice in one tab. Its button should show **Count: 2** and the other should still show **Count: 0**.

The literal `phx-click="increment"` registers the event. Nex passes the current state to `increment/1`. Its result replaces the count, and LiveView updates the button. Reloading starts a fresh counter.

Try adding a second button with `phx-click="reset"` and a handler `def reset(_state), do: %{count: 0}`.

Next, [submit a form](/docs/tutorial_03_forms).
