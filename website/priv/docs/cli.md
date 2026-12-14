# CLI reference

## Create a project

From the root of a Nex checkout, choose one of these commands.

```sh
bash scripts/install_dev.sh my_app --path ..
bash scripts/install_dev.sh workspace --path .. --starter saas
```

The script uses a temporary generator archive and runs `mix deps.get`. The `--path` option selects the parent directory relative to the current working directory. It defaults to the current directory. If you move the checkout, set `NEX_CHECKOUT` to its absolute path.

Run the remaining commands in the generated application directory containing `mix.exs`.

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

The generated Dockerfile uses a BuildKit named context to read the local framework during the build. Pass the path to the checkout from your app directory.

```sh
docker build --build-context nex_source=../nex -t my_app .
```

## Published generator

The Hex generator provides `mix nex.new`. Follow [installation](/docs/getting_started) for the published workflow and its differences from this checkout.
