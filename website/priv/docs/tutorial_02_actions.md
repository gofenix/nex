# Adding Interaction with Page Actions

Define actions alongside the page they update. A button on `/counter` posts to `/counter/increment`. The shorter `/increment` path addresses the root page.

## Counter Example

Create `src/pages/counter.ex`.

```elixir
defmodule MyApp.Pages.Counter do
  use Nex

  def mount(_req) do
    # Get current value from state, default to 0
    %{count: Nex.Store.get(:count, 0)}
  end

  def render(assigns) do
    ~H"""
    <div class="p-8 border rounded shadow">
      <h2 class="text-xl">Current Count: <span id="count">{@count}</span></h2>
      
      <!-- Click to send POST request to /counter/increment -->
      <button hx-post="/counter/increment"
              hx-target="#count"
              class="mt-4 px-4 py-2 bg-blue-500 text-white rounded">
        Increment +1
      </button>
    </div>
    """
  end

  # Define function with same name as hx-post path
  def increment(_req) do
    # Update server-side state
    new_count = Nex.Store.update(:count, 0, &(&1 + 1))
    
    Nex.text(Integer.to_string(new_count))
  end
end
```

## Read Dynamic Path Parameters

A `DELETE /messages/123/delete` request calls `delete(req)` in `src/pages/messages/[id].ex`. The action reads the ID from `req.query["id"]` and any submitted fields from `req.body`.

After deleting a message, return `Nex.empty()`. Use `hx-swap="outerHTML"` to remove the selected row, or `hx-swap="none"` to preserve the DOM.

Actions return a `Nex.Response` or rendered HEEx. See the [Action routing guide](/docs/core_action_guide) for the response helpers.

## Exercise: Reset the Counter

1.  Use `hx-post="/counter/reset"` and target `#count`.
2.  Define `reset(_req)` and call `Nex.Store.put(:count, 0)`.
3.  Return `Nex.text("0")` to update the existing counter, or `Nex.refresh(to: "/counter")` to reload the page with a new page ID.
