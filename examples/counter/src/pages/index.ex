defmodule Counter.Pages.Index do
  use Nex.Page

  def mount(), do: %{title: "Counter", count: 0}

  def render() do
    ~H"""
    <main class="counter" aria-label="Counter">
      <button phx-click="decrement" aria-label="Decrease">−</button>
      <output aria-live="polite">{@count}</output>
      <button phx-click="increment" aria-label="Increase">+</button>
    </main>
    """
  end

  def decrement(state), do: %{count: state.count - 1}
  def increment(state), do: %{count: state.count + 1}
end
