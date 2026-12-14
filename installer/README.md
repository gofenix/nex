# Nex New

Generate a Nex application with file-based routing and a local development server.

## Create a project

Install Git and Elixir 1.18 or later. Run `mix local.hex` and `mix local.rebar` if you need Hex and Rebar.

```sh
mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer
mix nex.new my_app
cd my_app
mix nex.dev
```

Open [localhost:4000](http://localhost:4000) and try **Increment** and **Reset**. To start with accounts and a database, choose `mix nex.new my_app --starter saas` when generating the project.

The generator runs `mix deps.get`. It fetches `nex_core` from the repository's `framework` directory and, for SaaS, `nex_base` from its own directory. Both follow `main`. Third-party dependencies come from Hex. Commit the generated `mix.lock` to pin the revisions used by your app.

Installing the archive again updates the generator for future projects. To update an existing app, run `mix deps.update nex_core` or, for SaaS, `mix deps.update nex_core nex_base`. Review the lockfile and run your tests before committing. The older Hex 0.5.1 generator uses HTMX.

## Contributor options

Use `--path DIR` to choose the project's parent directory. To test local framework changes, use `mix nex.new my_app --local /path/to/nex`. The app references the checkout by relative path. If you move it, set `NEX_CHECKOUT` to the new absolute path.

For a default Git project, build a Docker image with `docker build -t my_app .`. For a local checkout, pass its path to BuildKit from the generated application directory.

```sh
docker build --build-context nex_source=../nex -t my_app .
```

## What's Included

The generator creates a new Nex project with:

- File-based routing structure
- LiveView integration
- `AGENTS.md` plus a project-local skill at `.agents/skills/nex-project/SKILL.md`
- Local CSS and Geist fonts with system dark mode
- Hot reload in development
- Example pages and components

The default `basic` starter is the best first step when you want to learn Nex's page, API, and component model.

With `--starter saas`, it also adds:

- SQLite by default via NexBase
- Session-backed authentication
- Protected dashboard routes
- Project creation and archiving, task completion, profile settings and a private projects API
- Automatic schema bootstrap on app start

## Verify the generated app

Run `mix nex.check` to validate routes and handler signatures. Run `mix test` to exercise the starter. The basic example starts `Nex.Supervisor` in ExUnit so `Nex.Test` can render LiveView pages without a network listener.

To capture JSON in CI, compile first and keep Mix compilation messages out of the output file.

```sh
mix compile
mix do loadpaths --no-compile + nex.check --json > check.json
```

Keep runtime settings in `.env`. Set application-level Nex options with `Nex.Config.configure/1` during application startup or pass them to `{Nex.Supervisor, opts}` when supervising Nex yourself.

## Documentation

For more information about the Nex framework, see the [Nex framework contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) and the [GitHub repository](https://github.com/gofenix/nex).

## License

MIT
