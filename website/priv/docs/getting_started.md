# Installation

The LiveView guides use the Nex source checkout. Install Git and Elixir 1.18 or later with Mix. Check the installation with `elixir --version` and `mix --version`. If you need Hex and Rebar, run `mix local.hex` and `mix local.rebar` first. On Linux, only automatic reload requires `inotify-tools` (`sudo apt install inotify-tools` on Ubuntu or Debian).

## Create a LiveView project

```sh
git clone https://github.com/gofenix/nex.git
cd nex
bash scripts/install_dev.sh my_app --path ..
cd ../my_app
mix nex.dev
```

Open [localhost:4000](http://localhost:4000). Click **Increment** twice to reach 2, then **Reset** to return to 0.

The script creates `my_app` beside the checkout, installs project dependencies and leaves your Mix archives untouched. Keep the checkout in place. The generated project uses a relative path to its framework code. For accounts, SQLite and a protected dashboard, add `--starter saas` to the generation command.

<a id="counter-example"></a>

## Run an existing example

From the repository root, run these commands to try the counter without generating a project.

```sh
cd examples/counter
mix deps.get
mix nex.dev
```

The tutorials use the `Counter` module from this example. If you generated `my_app`, stay in that project and replace `Counter` with `MyApp` throughout the tutorials.

Continue with [your first page](/docs/tutorial_01_first_page) or [try the counter online](/examples/counter).

## Start a project with stable Hex packages

For an application using the published generator, run these commands in a separate directory.

```sh
mix archive.install hex nex_new
mix nex.new my_app
cd my_app
mix deps.get
mix nex.dev
```

The published `nex_new` 0.5.1 starter uses `nex_core` 0.5.1 and HTMX. Its welcome screen reads **Nex + HTMX**. This version does not include `Nex.Page`. For the LiveView tutorials, follow the checkout instructions above. If your version differs, check `mix.lock` for the resolved framework version.

For an existing app, review the [migration guide](/docs/release_notes) before switching its dependency to a local path. Use the [CLI reference](/docs/cli) to inspect routes and check the source.
