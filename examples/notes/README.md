# Notes

A single-user notebook with LiveView, NexBase and a local SQLite file. It needs no credentials, database server or custom JavaScript.

## Run

From `examples/notes` in the Nex checkout, use Elixir 1.18 or newer.

```sh
mix deps.get
mix nex.dev
```

Open [localhost:4000](http://localhost:4000). Choose **New note**, enter a title and start writing. Wait for **Saved** before closing the tab. Search matches titles and bodies. The editor stays open while you filter the sidebar. On small screens, use **← Notes** to return to the list.

Each note has an address such as `/notes/1`. Choose **Delete**, then **Cancel** or **Confirm delete**. A confirmed deletion is permanent.

## How it works

- `src/application.ex` creates the data directory and opens SQLite. The schema is created automatically. Data survives restarts in `data/notes.sqlite3`. Set `NOTES_DB` to choose a different file.
- `src/library.ex` uses parameterized NexBase queries. An update only touches an existing row. If another tab deletes the note, the next edit reports that it was not saved and refreshes the sidebar.
- `src/pages/index.ex` renders the shared workspace. `src/pages/notes/[id].ex` selects the editor by route ID. Each `phx-change` saves both fields. The connection processes saves and note switches in order.
- These pages use native LiveView `handle_event/3` because redirecting to a new note URL requires the socket. Search and editing use separate forms.

This demo has no authentication. Everyone with access to the server shares the same notebook. Keep it local. Concurrent edits use the last saved version.

## Verify

```sh
mix nex.check
mix test --warnings-as-errors
```

Unit tests use in-memory SQLite. The end-to-end test starts a development server on port 48712 with a temporary database. It submits real WebSocket events, including a save immediately followed by a note switch and a stale edit after deletion.
