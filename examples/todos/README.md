# Todos Example

A simple Todo app built with the Nex framework.

## Development

```bash
mix deps.get
mix nex.dev
```

Open http://localhost:4000

## Features

- Add todos with `hx-post="/create_todo"`.
- Toggle completion with `hx-post="/toggle_todo"`.
- Delete todos with `hx-post="/delete_todo"`. The action returns `Nex.empty()` so HTMX clears the item.
