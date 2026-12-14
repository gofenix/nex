# Nex

**Build interactive web apps in Elixir.** A file defines a route. Phoenix LiveView keeps page state on the server and sends HTML updates to the browser. Nex sets up the endpoint and browser client for you.

[Start here](#run-the-counter) · [Examples](examples/) · [Guides](website/priv/docs/) · [Framework contract](NEX_CONTRACT.md) · [Changelog](CHANGELOG.md)

> **Which version should I use?** This README follows `main`. The published `nex_new` and `nex_core` 0.5.1 packages use HTMX and lack `Nex.Page`. Use the checkout below for LiveView. Existing users can follow the [migration guide](website/priv/docs/release_notes.md).

## Run the counter

Install Git and Elixir 1.18 or later. On a fresh Mix installation, run `mix local.hex` and `mix local.rebar` first. On Linux, only automatic reload requires `inotify-tools` (`sudo apt install inotify-tools` on Ubuntu or Debian).

```sh
git clone https://github.com/gofenix/nex.git
cd nex/examples/counter
mix deps.get
mix nex.dev
```

Open [localhost:4000](http://localhost:4000) in two tabs. Click **+** in one. Each tab has its own count, and reloading starts it at zero.

To build a second page, save this as `src/pages/clicks.ex` in the running counter project. Visit [/clicks](http://localhost:4000/clicks).

```elixir
defmodule Counter.Pages.Clicks do
  use Nex.Page

  def mount(), do: %{title: "Clicks", count: 0}

  def render() do
    ~H"""
    <button phx-click="increment">Count: {@count}</button>
    """
  end

  def increment(state), do: %{count: state.count + 1}
end
```

The button names the event. Its handler returns the fields that changed. Nex merges them into the current page state, so `title` stays intact. The [full counter](examples/counter/src/pages/index.ex) uses the same pattern for both buttons.

## Start your own app

Stop the example server and run the following from the **repository root**. This creates a sibling directory called `my_app` and uses the framework in your checkout. Keep both directories together.

```sh
bash scripts/install_dev.sh my_app --path ..
cd ../my_app
mix nex.dev
```

Open [localhost:4000](http://localhost:4000) and click **Increment** or **Reset**. For accounts, a project dashboard and a local SQLite database, add `--starter saas` to the first command. See the [installer guide](installer/) for dependency and deployment options. Generated apps include a project guide for coding assistants at `.agents/skills/nex-project/SKILL.md`.

## Choose a route

| File | What it serves | Guide |
| --- | --- | --- |
| `src/pages/index.ex` | An interactive page at `/` with `use Nex.Page` | [Events and forms](website/priv/docs/tutorial_03_forms.md) |
| `src/pages/posts/[slug].ex` | HTML at `/posts/hello` with `use Nex`, rendered on request or at build time | [Rendering and regeneration](website/priv/docs/static_rendering.md) |
| `src/api/users/[id].ex` | An HTTP endpoint at `/api/users/42` with `use Nex` | [API routes](website/priv/docs/adv_api_guide.md) |

A LiveView event runs over the page connection. For an HTTP endpoint, define a method such as `get(req)` or `post(req)`. Read URL parameters from `req.query` and submitted data from `req.body`. Run `mix nex.routes` to inspect your routes and `mix nex.check` to validate them.

## Learn from working apps

All six [examples](examples/) run locally without API keys or a database server.

| Start with | Try this |
| --- | --- |
| [Counter](examples/counter/) | Change one value in a LiveView event. |
| [Todos](examples/todos/) | Edit a reminder, mark it complete and filter the list. |
| [Blog](examples/blog/) | Publish Markdown, regenerate the index and serve a JSON feed. |
| [Notes](examples/notes/) | Autosave an edit to SQLite and search for it after a restart. |
| [Chat](examples/chat/) | Open two tabs to see PubSub messages, presence and typing indicators. |
| [Dashboard](examples/dashboard/) | Sign up, create a project and check access to its tasks. |

For a larger codebase, explore [Best of Elixir](showcase/bestof_ex/). To try the interactive demos together, [run the documentation site](website/).

## Before deploying

- Interactive pages need a WebSocket connection. Mount can run more than once, so keep writes in authorized events. Use HTTP for login and other cookie changes.
- LiveView state belongs to the connection. Store durable data in a database such as SQLite or PostgreSQL with [NexBase](nex_base/). HTTP sessions use node-local memory by default. Review [multi-node options](website/priv/docs/scaling.md) before adding replicas.
- Keep `SECRET_KEY_BASE` stable across restarts. Behind a proxy, set `NEX_LIVE_ORIGIN` to the public origin and forward WebSocket upgrades on `/nex/live/websocket`. See the [deployment guide](website/priv/docs/tutorial_06_deployment.md) for OTP releases.

## Project

[Core](framework/) · [Architecture](docs/ARCHITECTURE.md) · [Contributing](CONTRIBUTING.md) · [Report a bug](https://github.com/gofenix/nex/issues/new/choose) · [Security](SECURITY.md) · [MIT license](LICENSE)
