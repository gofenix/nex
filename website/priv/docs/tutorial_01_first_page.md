# Your first page

Use the project you started in [Installation](/docs/getting_started). These examples use `Counter`, the module for the [counter example](/docs/getting_started#counter-example). If you generated `my_app`, replace `Counter` with `MyApp` in each example.

Create `src/pages/hello.ex` in your running project. Nex uses the filename to serve the page at `/hello`.

```elixir
defmodule Counter.Pages.Hello do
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

Visit [localhost:4000/hello](http://localhost:4000/hello). Click twice. You should see **Count: 2**.

## Follow one click

1. `mount()` returns the initial count. Keep this function free of writes because it runs again when the browser connects.
2. `render()` reads that value as `{@count}` inside HEEx.
3. The literal `phx-click` name registers the event. Nex calls `increment(state)` with the current page state.
4. The returned map updates only the supplied keys. LiveView sends the changed markup to the browser.

Open the same URL in another tab. The second count starts at zero. A full reload resets it too. Try the [counter demo](/examples/counter) and [add another event](/docs/tutorial_02_events).

## A page without events

For an ordinary HTML response, create `src/pages/about.ex` in the same project.

```elixir
defmodule Counter.Pages.About do
  use Nex

  def mount(_req), do: %{title: "About"}
  def render(assigns), do: ~H"<h1>{@title}</h1>"
end
```

Open `/about`. A plain page renders on the server without opening a LiveView connection. Put CSS in `priv/static/` and link it from the [document layout](/docs/adv_component_guide).
