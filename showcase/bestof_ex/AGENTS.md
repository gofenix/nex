# Best of Elixir

- Keep page queries and HEEx together in `src/pages/`. Use `use Nex`, read path and query parameters from `req.query` in `mount/1`, and extract shared rendering into `src/components/`.
- Keep GitHub requests and scheduled synchronization in `src/github.ex`, `src/syncer.ex` and `src/scheduler.ex`. Page requests should read stored results.
- Configure the database through `DATABASE_URL`. The application starts `NexBase.Repo`. Use `NexBase.from/1` and `NexBase.run/1` directly for ordinary queries.
- Use parameterized `NexBase.sql/2` for complex queries. Allowlist sort expressions and keep adapter-specific SQL compatible with SQLite and PostgreSQL.
- Run `mix test` here to check rankings, search, tag filters and detail pages. Follow the [README](README.md) to run a demo. The fixture script clears existing records, so use a disposable database.
