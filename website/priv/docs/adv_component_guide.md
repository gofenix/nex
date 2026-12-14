# Component-Based Development

Nex supports a powerful component-based development model, helping you build maintainable and reusable UI interfaces.

## 1. UI Components

UI Components are the most basic unit of reuse in Nex. They are typically stored in the `src/components/` directory, but you can define them in any module.

### Defining a Component
A component is just a normal function that receives `assigns` and returns a `~H` template.

```elixir
defmodule MyApp.Components.Buttons do
  use Nex

  def primary_button(assigns) do
    ~H"""
    <button>
      {render_slot(@inner_block)}
    </button>
    """
  end
end
```

### Using a Component
In a page, you can use the `<.component_name />` syntax to call it.

```elixir
def render(assigns) do
  ~H"""
  <div>
    <MyApp.Components.Buttons.primary_button>
      Submit Application
    </MyApp.Components.Buttons.primary_button>
  </div>
  """
end
```

## 2. Slots

Slots allow you to pass complex HTML content to components.

*   **Default Slot**: Rendered using `{render_slot(@inner_block)}`.
*   **Named Slots**: Passed using the `<:slot_name>` syntax and accessed via `{@slot_name}`.

```elixir
def card(assigns) do
  ~H"""
  <div>
    <div>
      {render_slot(@header)}
    </div>
    <div>
      {render_slot(@inner_block)}
    </div>
  </div>
  """
end

# Usage
~H"""
<.card>
  <:header>Card Title</:header>
  This is the main content of the card.
</.card>
"""
```

## 3. Layout Contract

`src/pages/_document.ex` is the HTML shell for your application. It must follow a set of "contracts" to ensure framework functionality works correctly. Use `src/pages/_app.ex` when you want a shared page wrapper around `@inner_content`.

### Core Variables
*   **`@inner_content`**: Must be rendered, representing the core HTML of the page. Use `{raw(@inner_content)}` to render it.
*   **`@title`**: Return a `title` key from mount to override the default "Nex App".

### Layout Example
```elixir
defmodule MyApp.Pages.Document do
  use Nex

  def render(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html>
      <head>
        <meta charset="UTF-8" />
        <title>{@title}</title>
        <link rel="stylesheet" href="/static/nex.css" />
      </head>
      <body>
        <nav>...</nav>
        <main>
          {raw(@inner_content)}
        </main>
      </body>
    </html>
    """
  end
end
```

Nex serves `priv/static/nex.css` at `/static/nex.css`. Use your own local stylesheet path if it differs. The document receives the title and inner content. Put page-specific metadata in `head(assigns)`. Nex supplies the LiveView endpoint and client scripts automatically. See the [blog](/examples/blog) for a shared layout.

## 4. Component Reuse Patterns

1.  **Single-File Components**: For UI fragments used only on the current page, you can define private functions (e.g., `defp my_widget(assigns)`) directly at the bottom of the page module.
2.  **Global Libraries**: Centralize common base components (buttons, inputs, cards) in `src/components/`.
3.  **Zero-Config Import**: Since `use Nex` automatically imports necessary macros for you, you don't need to manually `import Phoenix.Component`.

## 5. Events from another module

A button defined in a separate component module can emit `phx-click="increment"`. Register that name explicitly on the owning page because its template contains only the component call.

```elixir
defmodule MyApp.Components.Controls do
  use Nex

  def button(assigns) do
    ~H"""
    <button phx-click="increment">Count: {@count}</button>
    """
  end
end

defmodule MyApp.Pages.Counter do
  use Nex.Page
  events [:increment]

  def mount(), do: %{count: 0}

  def render() do
    ~H"""
    <MyApp.Components.Controls.button count={@count} />
    """
  end

  def increment(state), do: %{count: state.count + 1}
end
```
