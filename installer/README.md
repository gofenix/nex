# Nex New

Generate a Nex application with file-based routing and a local development server.

## Create a project from source

Install Git and Elixir 1.18 or later. Run `mix local.hex` and `mix local.rebar` if you do not have Hex and Rebar yet. On Linux, only automatic reload requires `inotify-tools` (`sudo apt install inotify-tools` on Ubuntu or Debian).

```sh
git clone https://github.com/gofenix/nex.git
cd nex
bash scripts/install_dev.sh my_app --path ..
cd ../my_app
mix nex.dev
```

Open [localhost:4000](http://localhost:4000) and click **Increment** to update the LiveView counter. To start with accounts and a database, run `bash scripts/install_dev.sh my_app --path .. --starter saas` instead of the basic generation command.

The script builds the generator in a temporary directory, preserves installed Mix archives and runs `mix deps.get`. The output directory is relative to your working directory. The project references the Nex checkout by relative path. If you move the checkout, set `NEX_CHECKOUT` to its absolute path before running Mix.

To build a Docker image, use BuildKit from the generated project and pass the checkout as a named context. Adjust the path if you renamed the checkout.

```sh
docker build --build-context nex_source=../nex -t my_app .
```

## Published generator

The published Hex 0.5.1 generator produces HTMX projects. Use the checkout instructions above for LiveView. If you install this development archive yourself, run `mix nex.new my_app --local /path/to/nex` to select the matching framework.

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
