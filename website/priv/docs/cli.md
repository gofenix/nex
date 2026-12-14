# CLI reference

## Create a project

Install the generator from Git, then create an app.

```sh
mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer
mix nex.new my_app
cd my_app
mix nex.dev
```

The generator runs `mix deps.get`. Nex packages come from Git and third-party dependencies come from Hex. Commit `mix.lock` to pin the revisions. See [installation](/docs/getting_started) for updates.

| Option | Effect |
| --- | --- |
| `--starter saas` | Include accounts, projects and SQLite. The default starter is `basic`. |
| `--path DIR` | Create the project inside this directory. Defaults to the working directory. |
| `--local /path/to/nex` | Use a contributor checkout for Nex dependencies. If you move it, set `NEX_CHECKOUT` to its new absolute path. |

For example, `mix nex.new workspace --starter saas` creates a second app in `workspace/`.

Run the following tasks in the generated application directory containing `mix.exs`.

## Development

```sh
mix deps.get
mix nex.dev --host 127.0.0.1 --port 4000
```

The development server watches source changes. Use `mix nex.start` to start a listener without development reload. Stop the current server before starting another on the same port.

## Inspect and check

```sh
mix nex.routes
mix nex.check
mix test
```

The routes task lists pages, native handlers and API methods. The check task validates source declarations and exits unsuccessfully on errors. A clean report cannot prove every runtime guard or connected interaction. Test those separately.

Use `--json` with either Nex task for machine-readable output. See the [migration notes](/docs/release_notes) for isolating Mix compilation output in scripts.

## Build and release

```sh
MIX_ENV=prod mix deps.get --only prod
MIX_ENV=prod mix nex.build
MIX_ENV=prod mix nex.routes --json
MIX_ENV=prod mix release
```

The build validates routes, writes the manifest and renders static paths. The production routes task reads the compiled manifest. A standalone release needs a supervised server. See [deployment](/docs/tutorial_06_deployment) before packaging an existing application.

Build a Git-based project with `docker build -t my_app .`. If you generated the project with `--local`, pass your checkout to BuildKit as a named context.

```sh
docker build --build-context nex_source=../nex -t my_app .
```
