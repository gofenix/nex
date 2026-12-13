# Quick Start

Get a Nex application up and running in just 5 minutes.

## 🛠️ Install Nex

It is recommended to install the Nex CLI tool via Hex:

```bash
mix archive.install hex nex_new
```

### Install from Source (Advanced Users)
If you want to experience the latest features, you can install from source:

1.  **Clone the Nex repository**:
    ```bash
    git clone https://github.com/gofenix/nex.git
    cd nex/installer
    ```

2.  **Compile and install the archive**:
    ```bash
    mix do deps.get, compile, archive.install
    ```

## 📦 Create a New Project

Run the `nex.new` task to create a new project directory.
The default starter is `basic`, which is the best way to learn Nex:

```bash
mix nex.new my_app
cd my_app
mix nex.dev
```

If you want the product-shaped starter instead, use `--starter saas`:

```bash
mix nex.new my_app --starter saas
cd my_app
mix nex.dev
```

Choose `basic` when you want the smallest possible scaffold around pages, APIs, and components.
Choose `saas` when you want auth, SQLite via NexBase, a protected dashboard, and starter CRUD on day one.

## Your first LiveView page

The examples here target the source checkout. Verify that your app uses a `nex_core` version with `Nex.Page` support. To try this checkout directly, replace the generated dependency with `{:nex_core, path: "/absolute/path/to/nex/framework"}` in `mix.exs` and run `mix deps.get`.

Replace `src/pages/index.ex` with this counter.

```elixir
defmodule MyApp.Pages.Index do
  use Nex.Page

  def mount(), do: %{count: 0}

  def render() do
    ~H"""
    <button phx-click="increment">Count: {@count}</button>
    """
  end

  def increment(state), do: %{count: state.count + 1}
end
```

Run `mix nex.dev` and open `http://localhost:4000`. Click the button twice to see **Count: 2**. Nex configures the endpoint and loads the LiveView client automatically.

## 📁 Project Structure

Nex's directory structure follows "convention over configuration," aiming to eliminate all unnecessary engineering complexity:

*   `src/`: **Core application code**
    *   `pages/`: Page modules (GET requests, automatically mapped to URLs).
    *   `api/`: JSON API modules.
    *   `components/`: Reusable UI components.
    *   `pages/_document.ex`: Global HTML shell.
    *   `pages/_app.ex`: Optional shared page wrapper.
    *   `application.ex`: OTP application entry point.
*   `.env`: Environment configuration file (automatically loaded).
*   `mix.exs`: Project dependency management.

## Verify Your App

Run `mix nex.check` to validate discovered routes and handler signatures. Use `mix nex.check --json` for machine-readable output. A check with errors exits unsuccessfully.

Inspect source declarations with `mix nex.routes` or `mix nex.routes --json`. Use `MIX_ENV=prod mix nex.routes --json` to inspect the compiled manifest even when the source tree is absent. Run `mix nex.check` separately to validate the source. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and request contracts, and write a route manifest to the app’s `ebin` directory. Pages render at request time by default. Opt in to [static generation and incremental regeneration](/docs/static_rendering) for public pages. To create a standalone release, run `MIX_ENV=prod mix release` after the build.

Test the handler directly in ExUnit. Check the connected button separately in a browser.

```elixir
defmodule MyApp.CounterTest do
  use ExUnit.Case
  alias MyApp.Pages.Index

  test "increment changes the initial count" do
    assert Index.increment(Index.mount()) == %{count: 1}
  end
end
```

Use `Nex.Test` for HTTP requests to native pages and APIs.

See the [Nex v0.5.1 Contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) for the full framework rules.
