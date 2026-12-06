```elixir
defmodule MyApp.Pages.Index do
  use Nex

  def mount(_req) do
    %{count: Nex.Store.get(:count, 0)}
  end

  def render(assigns) do
    ~H"""
    <div class="p-8">
      <h1>Count: <span id="count">{@count}</span></h1>
      <button hx-post="/increment" hx-target="#count" class="btn">+</button>
    </div>
    """
  end

  def increment(_req) do
    count = Nex.Store.update(:count, 0, &(&1 + 1))
    Nex.text(Integer.to_string(count))
  end
end
```
