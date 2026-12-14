# Dashboard

Generated from the SaaS starter with local dependencies. Run `mix deps.get`
and `mix nex.dev`, then open http://localhost:4000. Run `mix test` to test
the database and account boundaries. Edit the templates in
`installer/lib/nex/new/templates`, then run `mix run sync_dashboard.exs`
from `installer`. Add `--check` to detect drift without writing files.

Sign up at `/signup` or sign in at `/login`. Create and archive projects at `/dashboard`, select a project to add or complete tasks, and update your display name at `/settings`. All changes use CSRF-protected POST forms.

`GET /api/projects` returns the signed-in user's active projects as JSON. It returns HTTP 401 without an authenticated session. `GET /api/health` checks database connectivity without requiring a session.

`src/accounts.ex` handles users, `src/workspace.ex` manages projects, `src/data.ex` bootstraps the schema, and `src/plugs/require_auth.ex` protects private routes. SQLite files live in `db/` by default.

To use PostgreSQL, set `DATABASE_URL=postgresql://user:password@localhost:5432/dashboard` in `.env` and set `DATABASE_SSL` to match the server. Startup creates the schema in the configured database.
