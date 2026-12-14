# Todos

Run these commands from this directory and open http://localhost:4000.

```sh
mix deps.get
mix nex.dev
```

Add a reminder and select its text to edit it. Save the change or cancel.
Use the circle to mark a reminder complete, filter the list, or use × to delete it.

[The page](src/pages/index.ex) keeps the list in the current LiveView process.
The add form has a stable ID until a successful submission, so toggling a task
does not clear a draft. Filtering hides rows without removing their editors.
A fresh mount starts with an empty list. No database or custom JavaScript is required.

Run `mix test` for state and WebSocket checks.
