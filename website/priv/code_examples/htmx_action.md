```elixir
# POST /tasks/toggle_status?id=42
defmodule MyApp.Pages.Tasks do
  use Nex

  def toggle_status(req) do
    status = DB.toggle(req.query["id"])
    Nex.text(to_string(status))
  end
end
```
