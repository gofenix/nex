defmodule Counter.Pages.Index do
  use Nex.Page

  def mount() do
    %{
      title: "Counter App",
      count: 0
    }
  end

  def render() do
    ~H"""
    <div data-testid="counter-page" class="text-center py-12">
      <h1 class="text-4xl font-bold mb-4">Counter</h1>

      <div id="counter-display" data-testid="counter-value" class="text-6xl font-bold mb-8">
        {@count}
      </div>

      <div class="space-x-2">
        <button phx-click="decrement"
                data-testid="counter-decrement"
                class="btn">
          -
        </button>

        <button phx-click="reset"
                data-testid="counter-reset"
                class="btn">
          Reset
        </button>

        <button phx-click="increment"
                data-testid="counter-increment"
                class="btn">
          +
        </button>
      </div>
    </div>
    """
  end

  def increment(state), do: %{count: state.count + 1}
  def decrement(state), do: %{count: max(state.count - 1, 0)}
  def reset(_state), do: %{count: 0}
end
