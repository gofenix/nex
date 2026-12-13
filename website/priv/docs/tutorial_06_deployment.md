# Deployment

Both starters include a Dockerfile and an OTP application that starts HTTP in a release. Replace `my_nex_app` below with your generated application name.

## Build a standalone release

Build on the same operating system and CPU architecture as the target, with compatible system libraries.

```bash
export MIX_ENV=prod
mix deps.get --only prod
mix nex.build
mix release
```

Run `mix nex.build` before packaging each release. It validates routes, compiles the route manifest and generates HTML for static pages. Place public assets in `priv/static/` before the build. For example, `priv/static/logo.svg` is served at `/static/logo.svg`.

Deploy the entire `_build/prod/rel/my_nex_app/` directory. It includes the Erlang runtime and compiled modules. You can start it without Mix, the project source tree or a separate Elixir installation.

## Start the server

Generate a secret once with `openssl rand -hex 32` and store it in your deployment platform's secret manager. Supply the same `SECRET_KEY_BASE` to every instance and keep it stable across restarts. From the deployed directory, run:

```bash
HOST=0.0.0.0 PORT=4000 bin/my_nex_app start
```

These are the default listener settings. Set `HOST=127.0.0.1` to restrict access to the local machine. The generated application starts `Nex.Server` under its supervisor when the release launcher sets `RELEASE_NAME`. During local development, `mix nex.dev` and `mix nex.start` manage the listener themselves.

## Deploy with Docker

The first stage builds the release. The final stage copies only the release into an Alpine image with runtime libraries. Export `SECRET_KEY_BASE` in the calling shell before running the container.

```bash
docker build -t my_nex_app .
docker run --rm -p 4000:4000 -e SECRET_KEY_BASE my_nex_app
```

For the SaaS starter, mount a persistent volume with `-v my_nex_data:/app/db` before the image name to keep SQLite data across container replacements. For PostgreSQL, pass `-e DATABASE_URL -e DATABASE_SSL` with values configured in the environment. The application initializes the schema before accepting HTTP requests.

## Verify the deployment

Request `/` and check the rendered page. For the basic starter, request `/api/hello` and check the greeting. For SaaS, use `/api/health` as a readiness probe and check that `database` is `ready`. An unauthenticated request to `/dashboard` should redirect to `/login`.
