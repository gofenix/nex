```elixir
defmodule MyApp.Pages.Hello do
  use Nex.Page

  def mount(), do: %{count: 0}

  def render() do
    ~H"""
    <button phx-click="increment">
      Count: {@count}
    </button>
    """
  end

  def increment(state) do
    %{count: state.count + 1}
  end
end
```
