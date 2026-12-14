# nex_core

Nex maps files to Elixir page and API modules. The core package provides route discovery, request handling, a Phoenix LiveView endpoint, static generation and Mix tasks.

## Try a page

With Git and Elixir 1.18 or later, install the generator and start an application. On a fresh Mix installation run `mix local.hex` and `mix local.rebar` first.

```sh
mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer
mix nex.new my_app
cd my_app
mix nex.dev
```

The generator adds this dependency to `mix.exs`.

```elixir
{:nex_core, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "framework"}
```

Commit `mix.lock` to pin the Git revision and third-party packages fetched from Hex. Hex 0.5.1 uses HTMX. For existing apps, see the [migration guide](https://github.com/gofenix/nex/blob/main/website/priv/docs/release_notes.md).

Visit [localhost:4000](http://localhost:4000). Click **Increment** and **Reset**. In `src/pages/index.ex`, `mount()` initializes the count and `render()` defines the markup. A literal `phx-click="increment"` registers the event. Its handler returns a map of changed fields.

```elixir
def increment(state), do: %{count: state.count + 1}
```

For form submissions use `phx-submit` and a function such as `save(params, state)`. Validate the fields and check authorization on each event. Mount runs during the HTTP render and again on connection. Keep writes out of mount.

## Add an HTTP endpoint

Save this as `src/api/greetings/[name].ex` in the same app. Open [the greeting endpoint](http://localhost:4000/api/greetings/Ada).

```elixir
defmodule MyApp.Api.Greetings.Name do
  use Nex

  def get(req), do: Nex.json(%{hello: req.query["name"]})
end
```

HTTP handlers receive `Nex.Req`. Path parameters take precedence over query parameters in `req.query`. Read the body separately from `req.body`. For plain HTML pages, use `use Nex` with `mount(req)` and `render(assigns)`.

## Inspect and build

Run these tasks in an application directory.

| Command | Purpose |
| --- | --- |
| `mix nex.routes` | List routes and HTTP handlers. |
| `mix nex.check` | Validate file paths and handler signatures. |
| `mix test` | Exercise application behavior. |
| `MIX_ENV=prod mix nex.build` | Compile the route manifest and render static pages. |
| `MIX_ENV=prod mix release` | Package an application configured for OTP releases. |

[Framework contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) · [Deployment](https://github.com/gofenix/nex/blob/main/website/priv/docs/tutorial_06_deployment.md) · [Changelog](https://github.com/gofenix/nex/blob/main/framework/CHANGELOG.md)
