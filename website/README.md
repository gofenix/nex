# Nex website

The homepage runs a LiveView counter alongside the source from
[the counter snippet](priv/code_examples/index_page.md). The examples list comes
from [the repository catalog](../examples/catalog.exs). The blog demo compiles
posts from [the blog example](../examples/blog/priv/posts).

## Development

Run from the repository root with Elixir 1.18 or newer.

```sh
cd website
mix deps.get
mix nex.check
mix test
mix nex.dev
```

Open [localhost:4000](http://localhost:4000). Try the counter, open an example
under **Learn Nex by building**, or follow the links to Features, Docs and Get started.

The shared document loads [site.css](priv/static/site.css), [docs.css](priv/static/docs.css)
and [demos.css](priv/static/demos.css). Geist Sans and Geist Mono are served locally
under the [SIL Open Font License](priv/static/fonts/OFL.txt). The site follows the
system color scheme. Nex supplies the browser client on interactive pages.

## Production

From this directory, run `MIX_ENV=prod mix deps.get --only prod` and
`MIX_ENV=prod mix nex.build`. The build reads the local framework, repository
version, catalog and example Markdown. Keep the checkout layout intact.

For Docker, use the **repository root** as the build context.

```sh
docker build -f website/Dockerfile -t nex-website .
docker run --rm -p 4000:4000 -e SECRET_KEY_BASE -e NEX_LIVE_ORIGIN nex-website
```

Set these variables in the runtime environment before starting the container.

- Generate `SECRET_KEY_BASE` once with `openssl rand -hex 48`. Store it outside
  the repository and reuse it across instances and restarts.
- Behind a reverse proxy, set `NEX_LIVE_ORIGIN` to the exact public origin,
  for example `https://app.example.com`, without a path or trailing slash.
  Forward the public Host header and WebSocket upgrades on
  `/nex/live/websocket` to the app on port 4000. For local HTTP testing set
  `NEX_LIVE_ORIGIN=http://localhost:4000`.
