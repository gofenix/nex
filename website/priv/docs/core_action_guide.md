# Native forms on plain SSR pages

Use a local POST form for a write followed by navigation. Save this example as `src/pages/profile.ex`.

```elixir
defmodule MyApp.Pages.Profile do
  use Nex

  def mount(_req), do: %{name: Nex.Session.get(:name)}

  def render(assigns) do
    ~H"""
    <form method="post" action="/profile/save">
      <input name="name" value={@name} aria-label="Display name" required />
      <button>Save</button>
    </form>
    """
  end

  def save(req) do
    case req.body do
      %{"name" => name} when is_binary(name) ->
        Nex.Session.put(:name, String.trim(name))
        Nex.redirect("/profile")

      _ ->
        Nex.status(400)
    end
  end
end
```

Nex includes CSRF and page ID fields in local POST forms. The final URL segment selects the public handler. For `POST /users/42/save`, the handler in `src/pages/users/[id].ex` receives `req.query["id"] == "42"`. Submitted fields live in `req.body`.

Name the argument `req` or `_req`, or match `%Nex.Req{}` explicitly. Use private functions for helpers. Return a `Nex.Response` or HEEx. Run `mix nex.check` to validate signatures.

For an in-place update, use a [LiveView form](/docs/tutorial_03_forms) with a page event instead.
