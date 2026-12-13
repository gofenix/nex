# What is Nex?

Nex maps Elixir files to routes. A page in `src/pages/tasks.ex` serves `/tasks`. An API in `src/api/tasks.ex` serves `/api/tasks`.

## Choose a page model

- For interactive controls, use [LiveView pages](/docs/core_liveview_guide). A `Nex.Page` module initializes state, renders HEEx and handles browser events.
- For HTML on each request, use [native SSR](/docs/tutorial_01_first_page) with `use Nex`. A [native form](/docs/core_action_guide) can submit to a named HTTP handler.
- For public pages, choose [static rendering or ISR](/docs/static_rendering) to generate HTML at build time and optionally refresh it after an interval.
- For [JSON APIs](/docs/adv_api_guide), read URL parameters from `req.query` and submitted values from `req.body`.

Try the [quick start](/docs/getting_started) or browse the [documentation index](/docs/index). Upgrading an existing app? Read the [migration notes](/docs/release_notes).
