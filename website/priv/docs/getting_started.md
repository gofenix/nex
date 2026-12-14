# Installation

Install Git and Elixir 1.18 or later with Mix. Check the installation with `elixir --version` and `mix --version`. If you need Hex and Rebar, run `mix local.hex` and `mix local.rebar` first. On Linux, automatic reload requires `inotify-tools` (`sudo apt install inotify-tools` on Ubuntu or Debian).

## Create a LiveView project

```sh
mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer
mix nex.new my_app
cd my_app
mix nex.dev
```

Open [localhost:4000](http://localhost:4000). Click **Increment** twice to reach 2, then **Reset** to return to 0. Continue with [your first page](/docs/tutorial_01_first_page).

For accounts, SQLite and a protected dashboard, choose `mix nex.new my_app --starter saas` when creating the project.

## How dependencies work

The generator installs from the `installer` directory on GitHub. It runs `mix deps.get` for the new app. Both starters use this framework dependency in `mix.exs`.

```elixir
{:nex_core, git: "https://github.com/gofenix/nex.git", branch: "main", sparse: "framework"}
```

The SaaS starter also fetches [NexBase](/docs/database_guide) from Git. Third-party dependencies still come from Hex. Commit `mix.lock` so other developers and builds use the same revisions.

Reinstalling the generator affects future projects. To update this app, use `mix deps.update nex_core` or, for SaaS, `mix deps.update nex_core nex_base`. Review the lockfile and run the tests before committing.

The older Hex 0.5.1 generator creates HTMX apps. Its framework lacks `Nex.Page`. For an existing app, review the [migration guide](/docs/release_notes) before changing dependencies.

<a id="counter-example"></a>

## Run an example from source

To explore the [counter demo](/examples/counter) locally, stop any server on port 4000 and run these commands in a separate directory.

```sh
git clone https://github.com/gofenix/nex.git
cd nex/examples/counter
mix deps.get
mix nex.dev
```

The example uses the `Counter` namespace and **+** and **−** buttons. The tutorials use the generated `MyApp` application. For local framework development, see the [CLI reference](/docs/cli).
