# Create Your First Page

In Nex, creating a page is very intuitive. You just need to create an Elixir module in the `src/pages/` directory and follow the `mount` and `render` conventions.

## 1. Basic Page Structure

A typical Nex page consists of two parts:

1.  **`mount/1`**: Receives `Nex.Req` and initializes the page.
2.  **`render/1`**: Defines the UI using HEEx templates.

### Example: Hello World

Create `src/pages/hello.ex`:

```elixir
defmodule MyApp.Pages.Hello do
  use Nex

  # 1. Initialize data
  def mount(_req) do
    %{
      name: "World",
      time: Time.utc_now()
    }
  end

  # 2. Render template
  def render(assigns) do
    ~H"""
    <div class="p-10 shadow-lg rounded-xl bg-white">
      <h1 class="text-3xl font-bold">Hello, {@name}!</h1>
      <p class="text-gray-500 mt-2">Current server time: {@time}</p>
    </div>
    """
  end
end
```

## 2. Core Function Analysis

### `mount(req)`
*   **Input**: A `Nex.Req` struct. Read URL path and query parameters from `req.query`. Use `mount(_req)` when the request is unused.
*   **Output**: A plain map supplies assigns to the `render/1` template (e.g., `{@name}`). Return a `Nex.Response` to respond directly. For example, `Nex.status(404)` renders the standard error page.

### `render(assigns)`
*   **Input**: The `assigns` returned by `mount`.
*   **Syntax**: Uses the `~H` sigil, supporting standard HTML and HEEx syntax (e.g., `{@var}` interpolation, `:if={condition}` and `:for={item <- list}` directives).

## 3. Layout Constraints

Nex first wraps page content in `src/pages/_app.ex` when present, then in the HTML shell from `src/pages/_document.ex`.

**Important Rule**:
The Layout template must contain `<head>` and `<body>` tags. Nex automatically injects:
- `<meta name="csrf-token">` before `</head>` (enables CSRF protection for HTMX)
- A JS snippet before `</body>` (configures HTMX headers and page ID tracking)

You do **not** need to add these manually.

## Exercise: Personal Card

Try creating `src/pages/about.ex` to display your name, profession, and a short bio.

1.  Define your info in `mount`.
2.  Use Tailwind CSS in `render` to style it.
3.  Visit `http://localhost:4000/about` to see the result.
