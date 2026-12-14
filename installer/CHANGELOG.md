# Changelog

All notable changes to the Nex framework will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

- Fetch Nex Core and NexBase from Git by default. Pass `--local PATH` to develop against an existing checkout.
- Generate LiveView projects straight from a source checkout with local package paths and no changes to installed archives.
- Include tests for the counter and JSON API in the basic starter.
- Ship local Geist fonts and styles in both starters.
- Add project tasks, profile settings and a session-protected projects API to the SaaS starter.
- Generate a LiveView counter and native CSRF-protected POST forms.
- Prevent browser favicon requests from adding a sign-in warning to the SaaS signup page.

## [Nex 0.5.1] - 2026-12-13

### Added

- Add templates for building standalone OTP releases.

### Changed

- Capture the installer version at compile time so generated projects use matching Nex Core and Nex Base dependency requirements.

## [Nex 0.5.0] - 2026-12-07

### Changed
- **HTMX-only starters**: Removed the `--frontend` flag and Datastar templates so `basic` and `saas` starters follow the unified v0.5 HTMX contract (`NEX_CONTRACT.md`).
- **v0.5 contract templates**: Updated all generated starter pages, APIs, `AGENTS.md`, and `.agents/skills/nex-project/SKILL.md` to use `mount(req)`, explicit action paths, `Nex.Config.configure/1`, `mix nex.check`, and `Nex.Test`.
- **Slimmed installer**: Extracted templates into EEx files and reduced `installer/lib/` by 56.3% with zero behavioral regressions.

## [Nex 0.4.3] - 2026-06-06

### Added
- **Generator submodules**: Added `Nex.New.*` helper modules for options, generation, messages, and starter templates behind the existing `mix nex.new` task interface.
- **Project-local AI skill**: Generated apps now include `.agents/skills/nex-project/SKILL.md` and `.agents/skills/nex-project/agents/openai.yaml` alongside `AGENTS.md`.

### Changed
- **Task organization**: Refactored `Mix.Tasks.Nex.New` into delegated modules so starter templates and generation logic are no longer concentrated in a single file.
- **AI bootstrap docs**: Generated `AGENTS.md` now points to the project skill as the canonical rule source instead of duplicating the full rule set.

## [0.4.2] - 2026-03-27

### Added
- **SaaS starter**: Added `mix nex.new my_app --starter saas` to generate a NexBase-backed starter with SQLite by default, session auth, protected dashboard pages, automatic schema bootstrap, and starter project CRUD.

### Fixed
- **Generated SaaS starter**: Added the SQLite adapter dependency required for the default SQLite path, aligned generated page actions with the `%Nex.Req{}` contract, and removed generated template issues that caused warnings or startup failures.

### Changed
- **Starter messaging**: Clarified in the CLI help, README, and website docs that `basic` remains the default starter while `saas` is the explicit product-oriented option.

## [0.4.1] - 2026-03-14

### Fixed
- **Installer archive compilation**: Replaced compile-time `VERSION` file reads in `Mix.Tasks.Nex.New` with runtime version lookup from application metadata, fixing `mix archive.install hex nex_new` failures when `VERSION` is not present in installer build paths.

### Changed
- **Updated dependency**: `nex_core ~> 0.4.1`

## [0.3.9] - 2026-02-21

### Changed
- **Updated dependency**: `nex_core ~> 0.3.9`

## [0.3.8] - 2026-02-20

### Changed
- **Updated dependency**: `nex_core ~> 0.3.8`

## [0.3.7] - 2026-02-20

### Changed
- **Updated dependency**: `nex_core ~> 0.3.7`

## [0.3.6] - 2026-02-20

### Changed
- **Updated dependency**: `nex_core ~> 0.3.6`

## [0.3.3] - 2026-02-07

### Changed
- **Automated CSRF Protection**: Generated projects no longer need manual CSRF tags — framework handles it automatically.
- **Refined Installer**: Added reserved name validation, automatic git initialization, and `.formatter.exs` generation.
- **Updated dependency**: `nex_core ~> 0.3.3`

## [0.3.1] - 2026-01-02

### Changed
- **BREAKING: Unified `use Nex` Interface**: All generated templates now use `use Nex` instead of `use Nex.Page`, `use Nex.Api`, etc.
  - Framework automatically detects module type based on path
  - Generated projects use the simplified, unified interface
  - Aligns with framework's breaking change to remove all `use Nex.*` modules
- **Project Template**: Updated generated project dependency from `nex_core ~> 0.3.0` to `nex_core ~> 0.3.1`
- **Removed AI Helper Files**: Removed CLAUDE.md and .cursor/rules generation to keep project templates minimal

## [0.3.0] - 2025-12-31

### Changed
- **Project Template**: Updated generated project dependency from `nex_core ~> 0.2.4` to `nex_core ~> 0.3.0`
  - New projects will use the latest framework version with standardized request/response system

## [0.2.4] - 2025-12-30

### Changed
- **Project Template**: Updated generated project dependency from `nex_core ~> 0.2.3` to `nex_core ~> 0.2.4`
  - New projects will use the latest framework version with RESTful API support and SSE fixes

## [0.2.3] - 2025-12-30

### Changed
- **Project Template**: Added `hx-boost="true"` to body tag in generated layout template
  - New projects automatically get HTMX boost for smoother page transitions
  - Converts regular links to AJAX requests while maintaining browser history
  - Progressive enhancement: gracefully degrades when JavaScript is disabled

## [0.2.2] - 2025-12-28

### Fixed
- **Mix.Tasks.Nex.New**: Updated generated project dependency from `nex_core ~> 0.1` to `nex_core ~> 0.2.2` to use latest framework version

## [0.2.1] - 2025-12-28

### Fixed
- **Mix.Tasks.Nex.New**: Fixed Documentation link in generated projects, corrected from incorrect `aspect-build/nex` to `gofenix/nex`

## [0.2.0] - 2025-12-28

### Added
- **Mix.Tasks.Nex.New**: Automatically creates Dockerfile and .dockerignore when generating projects
  - Uses Alpine Linux base image, small image size (~150-200MB)
  - Simplified single-stage build, easy to understand and maintain
  - README includes Docker deployment instructions

### Changed
- **Deployment**: Switch to Docker as standard deployment method, removed `mix nex.release` command
- **Documentation**: Updated generated project README template with Docker deployment instructions

## [0.1.2] - 2025-12-28

### Changed
- **Mix.Tasks.Nex.Dev**: Automatically checks and installs missing dependencies to prevent startup failures due to not running `mix deps.get`
- **Mix.Tasks.Nex.New**: Automatically runs `mix deps.get` after project creation, users can directly run `mix nex.dev` to start the project

### Fixed
- **Mix.Tasks.Nex.Dev**: Fixed `app_name` type error to ensure `Application.ensure_all_started/2` receives atom type parameter

## [0.1.1] - 2025-12-28

### Fixed
- **Installer Package**: Fixed VERSION file path issue that prevented `mix archive.install hex nex_new` from working
- **Package Structure**: Both `nex_core` and `nex_new` now include their own VERSION, README.md, and CHANGELOG.md files instead of referencing parent directory

## [0.1.0] - 2025-12-28

### Published
- **Hex.pm Release**: Published `nex_core` v0.1.0 to Hex.pm at https://hex.pm/packages/nex_core/0.1.0
- **Hex.pm Release**: Published `nex_new` v0.1.0 to Hex.pm at https://hex.pm/packages/nex_new/0.1.0
- **Documentation**: Published documentation to HexDocs at https://hexdocs.pm/nex_core/0.1.0 and https://hexdocs.pm/nex_new/0.1.0

### Changed
- **Naming**: Renamed framework core package to `nex_core`, renamed project generator to `nex_new` to resolve Hex.pm naming conflicts.
- **Version Management**: Installer and framework now share a single VERSION file for synchronized releases
- **Dependencies**: Added `ex_doc` as dev dependency for documentation generation

## [0.1.0] - 2025-12-28

### Added
- **Nex.CSRF**: Added CSRF protection module to prevent cross-site request forgery attacks
  - `Nex.CSRF.generate_token/0` - Generate CSRF token
  - `Nex.CSRF.input_tag/0` - Generate form hidden field
  - `Nex.CSRF.hx_headers/0` - Generate HTMX hx-headers attribute
  - `Nex.CSRF.validate/1` - Validate CSRF token in requests
  - Auto-injected into pages, HTMX requests automatically carry `X-CSRF-Token` header
  - POST requests automatically validate CSRF token
- **Nex.RouteDiscovery**: Added dynamic route discovery module supporting file-system-based automatic route discovery
  - Supports single-parameter dynamic routes `[param]` (e.g., `users/[id].ex` matches `/users/123`)
  - Supports named parameter routes `[slug]` (e.g., `posts/[slug].ex` matches `/posts/hello-world`)
  - Supports multi-parameter dynamic routes (e.g., `posts/[year]/[month].ex` matches `/posts/2024/12`)
  - Supports wildcard routes `[...path]` (e.g., `docs/[...path].ex` matches any level of path)
  - Supports mixed routes (e.g., `files/[category]/[...path].ex`)
  - Route caching mechanism (ETS), auto-refresh on file changes in development
  - Route priority sorting: static routes > dynamic routes > wildcard routes
- **Examples**: Added `dynamic_routes` example project showcasing all dynamic route types
- **Mix.Tasks.Nex.New**: Global project generator to create complete Nex projects from scratch
  - `mix nex.new my_app` - Create complete project structure (no need to run mix new first)
  - Supports specifying path `mix nex.new my_app --path ~/projects`
  - Automatically generates clean mix.exs, no need to clean up lib/ and test/
  - Packaged as Mix archive via `installer/` directory
- **Mix.Tasks.Nex.Release**: Added production build task
  - `mix nex.release` - Compile and package for deployment
  - Automatically generates optimized Dockerfile for containerized deployment

### Changed
- **Nex.Handler**: Refactored route parsing logic to prioritize `Nex.RouteDiscovery` for dynamic route matching
  - `resolve_page_module/1` now supports filename-based dynamic parameter extraction
  - `resolve_api_module/1` also supports dynamic routes
  - `resolve_action/1` supports POST actions under dynamic routes
  - Retained legacy route logic for backward compatibility
- **Nex.Reloader**: Automatically clears route cache on file changes to ensure new routes take effect immediately
- **Nex.Reloader**: Automatically disables hot reload in production
  - `Nex.Reloader.enabled?/0` checks if enabled (only in `:dev` environment)
  - Production environment does not inject live reload WebSocket script
  - Environment configured via `Application.get_env(:nex, :env)`
- **Mix.Tasks.Nex.Dev**: Refactored process startup logic, using `Nex.Supervisor` instead of manually starting individual processes
  - Before: Manually starting Store, PubSub, Reloader (no supervision)
  - Now: Unified management through `Nex.Supervisor.start_link()` (with supervision)

### Added (Earlier)
- **Nex.Supervisor**: Added framework-level supervision tree module to uniformly manage Nex core processes (Store, PubSub, Reloader)
  - Any process crash automatically restarts, improving framework reliability
  - Completely transparent to users, no additional configuration required
  - Follows OTP best practices

### Security
- **Nex.Handler**: Fixed atom exhaustion vulnerability (CVE-level security issue) by replacing `String.to_atom/1` with `String.to_existing_atom/1` for user-supplied input. This prevents attackers from crashing the server by requesting random paths like `/api/random_1`, `/api/random_2`, etc.
- **Nex.Handler**: Improved privacy by moving `page_id` from request payload to HTTP header (`X-Nex-Page-Id`), preventing exposure in browser dev tools and network logs
- **Nex.Store**: Added automatic process dictionary cleanup after each request using `Plug.Conn.register_before_send/2`, preventing potential session leakage when HTTP server processes are reused

### Performance
- **Nex.Store**: Optimized `touch_page/1` to use `:ets.match/2` instead of `:ets.foldl/3`, reducing complexity from O(n) to O(m) where m is the number of keys for a specific page. This significantly improves performance when the ETS table contains many pages.

### Removed
- **Mix.Tasks.Nex.Init**: Removed `mix nex.init` task. Now recommend using `mix nex.new` from `installer` to create projects, to maintain framework simplicity and single responsibility principle.

### Fixed
- **Nex.Env**: Fixed `.env` file loading to correctly resolve project root directory using `Mix.Project.app_path()` instead of relying on current working directory
- **Nex.Env**: Fixed environment variables not being accessible via `System.get_env/1` by explicitly setting loaded variables to system environment after Dotenvy parsing
- **Nex.Env**: Added debug logging to show which `.env` files are being loaded, their paths, and how many variables were loaded
- **Mix.Tasks.Nex.Dev**: Fixed user application not being started, which prevented application supervision trees (like Finch for HTTP clients) from running

### Added
- **Documentation**: Added comprehensive `application.md` guide explaining Application modules and supervision trees
- **Examples**: All example projects now include a default `Application` module template with documentation
- **Examples**: Added `chatbot_sse` example demonstrating SSE streaming with HTMX SSE extension for zero-JavaScript real-time streaming
- **Getting Started**: Updated quick start guide to include Application module setup

### Changed
- **SSE Handler**: SSE endpoints are detected by checking for `stream/2` or `stream/1` function
- **Handler**: SSE format now supports plain text for `message` event type (for HTMX SSE extension compatibility) while maintaining JSON format for other event types
- **Nex.Env**: Improved `.env` file path resolution to work correctly regardless of where `mix nex.dev` is executed from
- **Nex.Env**: Enhanced error handling to show specific error messages when `.env` file loading fails
- **Examples**: All example projects (`chatbot`, `guestbook`, `todos`) now have `Application` modules configured in `mix.exs`
- **Live Reload**: Migrated from HTTP polling to WebSocket push for instant file change notifications without network request spam
