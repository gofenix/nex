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

## 🚀 5-Minute Hello World

1.  **Create your first page**:
    Nex uses file system routing. Write the following in `src/pages/index.ex`:

    ```elixir
    defmodule MyApp.Pages.Index do
      use Nex

      def mount(_req) do
        %{message: "Hello, Nex!"}
      end

      def render(assigns) do
        ~H"""
        <div class="p-8 text-center">
          <h1 class="text-4xl font-bold text-indigo-600">{@message}</h1>
          <p class="mt-4 text-gray-600">Welcome to the minimalist server-driven Web world.</p>
          <button hx-post="/say_hi"
                  hx-target="#response"
                  class="mt-6 px-4 py-2 bg-indigo-500 text-white rounded">
            Click Me
          </button>
          <div id="response" class="mt-4 font-semibold text-green-600"></div>
        </div>
        """
      end

      def say_hi(_req) do
        Nex.html("<span>Hello from your Nex action!</span>")
      end
    end
    ```

2.  **Run the development server**:
    ```bash
    mix nex.dev
    ```

3.  **Visit the page**:
    Open your browser and go to `http://localhost:4000`. Try clicking the button and experience interaction without a full page refresh.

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

Run `mix nex.check` to validate discovered routes, static HTMX targets, and handler signatures. Use `mix nex.check --json` for machine-readable output. A check with errors exits unsuccessfully.

Inspect source declarations with `mix nex.routes` or `mix nex.routes --json`. Use `MIX_ENV=prod mix nex.routes --json` to inspect the compiled manifest even when the source tree is absent. Run `mix nex.check` separately to validate the source. Run `MIX_ENV=prod mix nex.build` to compile the app, validate routes and request contracts, and write a route manifest to the app’s `ebin` directory. Pages render at request time by default. Opt in to [static generation and incremental regeneration](/docs/static_rendering) for public pages. To create a standalone release, run `MIX_ENV=prod mix release` after the build.

Use `Nex.Test` in ExUnit to send requests through `Nex.Router`. For the Hello World page above, add this test:

```elixir
defmodule MyApp.HelloTest do
  use ExUnit.Case
  use Nex.Test

  test "the root action returns a greeting" do
    page = get("/") |> assert_status(200)

    hx_post("/say_hi", %{}, from: page)
    |> assert_status(200)
    |> assert_html("Hello from your Nex action!")
  end
end
```

HTMX request helpers set `HX-Request`. Use `from: conn` to carry cookies and the page ID, and `csrf: false` to exercise CSRF rejection. Use `assert_redirect/2` or `assert_hx_header/3` for redirect and HTMX response assertions.

See the [Nex v0.5.1 Contract](https://github.com/gofenix/nex/blob/main/NEX_CONTRACT.md) for the full framework rules.
