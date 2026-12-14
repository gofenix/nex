# Contributing to Nex

Start with the [quick start](README.md#run-the-counter) and the [architecture overview](docs/ARCHITECTURE.md). Each package and application has its own Mix project. Use English for code, comments, documentation and commits.

## Make a change

1. Describe the problem with a small example. For a bug, add a test that reproduces it. For a new API, show the proposed calling code.
2. Before a framework change, add an unreleased changelog entry. Keep public behavior aligned with the [framework contract](NEX_CONTRACT.md). Include migration steps for breaking changes.
3. Test the affected project. For example, run these commands from the repository root for framework changes.

```sh
cd framework
mix deps.get
mix test --warnings-as-errors
```

## Check related projects

Run the relevant checks from the repository root. For the installer, run `mix deps.get` inside `installer/` first.

| Change | Command |
| --- | --- |
| Repository structure or documentation | `bash scripts/check-structure.sh` |
| Example apps and shared interaction behavior | `bash scripts/test-examples.sh` |
| Dashboard and SaaS templates | `(cd installer && mix run sync_dashboard.exs --check)` |
| Generator and starter apps | `(cd installer && mix test --include e2e_server)` |
| Git installation and both starters against a local snapshot | `bash scripts/test-git-install.sh` |
| Local Hex archives and standalone releases | `bash scripts/test-packages.sh` |

## Open a pull request

Keep the change focused. Use an imperative Conventional Commit subject of at most 50 characters, such as `fix(router): preserve repeated query keys`. Include reproduction steps, test results and any remaining risks. For UI changes, include screenshots of the affected interaction.

[Project principles](docs/CONSTITUTION.md) · [Agent instructions](AGENTS.md) · [Versioning](docs/VERSIONING.md) · [Private security reports](SECURITY.md)
