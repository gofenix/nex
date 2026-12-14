# Best of Elixir

Explore Elixir projects by star growth, search the project directory, and browse tags. The app uses Nex for page routes and NexBase for database queries.

## Run a local demo

Use Elixir 1.18 or later in the Nex checkout. The app depends on the local framework, NexBase, and shared example test helpers.

From the repository root, run the following in a fresh checkout. The fixture script **deletes existing project, tag, and statistics data**. Use a new SQLite database as shown and make sure no local `.env` or `.env.dev` overrides `DATABASE_URL`.

```sh
cd showcase/bestof_ex
mix deps.get
demo_dir="$(mktemp -d)"
export DATABASE_URL="sqlite://$demo_dir/demo.db"
mix run --no-start test/support/prepare_data.exs
mix nex.dev
```

Open [the home page](http://localhost:4000) and search for Phoenix on [the projects page](http://localhost:4000/projects). The fixture includes Phoenix Live Dashboard, its star history, and the Dashboard tag. Keep the same shell to reuse the temporary database.

The scheduler attempts a GitHub star update after one minute and a full sync after five minutes. The initial sample data requires no GitHub credentials.

## Run the tests

From this directory, run `mix test`. The HTTP test starts a server on port 4216 and prepares its own SQLite database under `tmp/test_artifacts/`. It checks rankings, project search, tag filters, detail routes, and missing records.
