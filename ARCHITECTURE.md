# Nex Monorepo Architecture

## Page and API boundaries

Nex discovers pages under `src/pages/` and APIs under `src/api/`. Both page models use the same file routing conventions.

- Native `use Nex` pages render HTML on request, at build time, or with incremental regeneration. Only plain SSR pages expose native HTTP form handlers. These handlers and API methods receive `Nex.Req`.
- Interactive `use Nex.Page` modules run on Phoenix LiveView. Nex supplies the endpoint and client scripts. The page owns its state, and registered events update that state through map patches. Events do not add HTTP routes.

See the [framework contract](NEX_CONTRACT.md) for callback signatures and registration rules.

## Root Layout

The Nex repository is a disciplined monorepo with four top-level concerns:

- Published packages: `framework/`, `installer/`, `nex_base/`
- First-party apps: `examples/`, `showcase/`, `website/`
- Tooling: `scripts/`, `.github/workflows/`
- Isolated internal assets: `internal/`

The root should not accumulate ad-hoc working directories, archived package snapshots, or agent scratch space.

## Examples Gallery

The [six examples](examples/) progress from LiveView state and forms through file-based rendering, persistence, PubSub, and a SaaS dashboard. Each app runs from the checkout without external services. Shared CSS and fonts live in `examples/shared/static/`. The [SaaS templates](installer/lib/nex/new/templates/saas/) define the starter demonstrated by Dashboard.

[Best of Elixir](showcase/bestof_ex/) lives outside the learning sequence. The legacy `auth_demo` and `energy_dashboard` apps live under [internal/regression](internal/regression/) for regression testing only.

The gallery metadata lives in `examples/catalog.exs`. That file is the single source of truth for:

- batch example tests
- compatibility verification
- the website examples section
- the GitHub Actions matrix for example-owned tests

Each retained example owns its own acceptance tests:

- `test/e2e/*_test.exs` for example-specific behavior
- `test/support/` for the thinnest local adapter layer

Shared test helpers live in `examples/test_support/`. The shared layer may provide infrastructure, but it must not own example specs.

## Website

`website/` is a first-party Nex app inside the monorepo. It should:

- depend on local path packages from the same checkout
- read the root `VERSION` instead of hardcoding release strings
- read `examples/catalog.exs` instead of maintaining a duplicate example list

Public documentation and article content belongs under `website/priv/docs/` or `website/priv/content/`.

## Internal Assets

`internal/` is the only allowed home for versioned assets that are not part of the public product surface, such as:

- agent instructions
- editor rule files
- workflow notes
- operational playbooks

Those files should not live under `examples/` or `website/`.

## Structural Guardrails

The repository should not contain:

- `showcase/`
- root `e2e/`
- `.sisyphus/`
- archived package snapshots such as `nex_base-0.x.y/`
- deleted or half-deleted examples such as `examples/agent_demo/`

Run `./scripts/check-structure.sh` to validate the expected structure.
