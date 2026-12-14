# Installation

The LiveView guides follow the source checkout. Use the counter project to try them without installing a generator or changing a dependency.

## Run LiveView from the checkout

Install Git and Elixir 1.18 or later with Mix. Check the installation with `elixir --version` and `mix --version`. If this is your first Mix project, accept the prompts to install Hex and Rebar.

```sh
git clone https://github.com/gofenix/nex.git
cd nex/examples/counter
mix deps.get
mix nex.dev
```

If you already have the repository, start in `examples/counter` and run the last two commands. Open [localhost:4000](http://localhost:4000). Press **+** twice, then **−** once. The counter should read 1.

The example depends on `../../framework` in the same checkout. Its application module is `Counter`. Where other guides use `MyApp`, substitute the module name from your own project.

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
