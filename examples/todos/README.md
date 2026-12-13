# Todos Example

A simple Todo app built with the Nex framework.

## Development

```bash
mix deps.get
mix nex.dev
```

Open http://localhost:4000

## Features

- The form submits `create_todo` using `phx-submit`.
- Each item component sends its ID using `phx-value-id` with `phx-click`.
- The page registers `events [:toggle_todo, :delete_todo]` because these bindings live in a separate component.
- Todos live in the connected LiveView process. A full reload starts a new list.
