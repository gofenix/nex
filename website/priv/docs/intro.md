# What is Nex?

Nex is an Elixir web framework with file-based routing. An interactive page keeps its template and event handlers together. You write Elixir and HEEx. Nex loads the Phoenix LiveView client and connects it to the server.

[Run the counter](/getting_started) or [try it online](/examples/counter). The LiveView guides describe the source checkout. See [installation](/docs/getting_started) for the stable Hex workflow.

## Start with a page

Put a file in `src/pages/` to give it a URL. For example, `src/pages/tasks.ex` serves `/tasks`. In a `use Nex.Page` module, return initial state from `mount()`, display it in `render()`, then handle browser events by returning the changed values.

- [Handle a click](/docs/tutorial_02_events) to see how a state change reaches the browser.
- [Build a form](/docs/tutorial_03_forms) to preview input and submit a task.
- [Choose where to store data](/docs/tutorial_04_state) before you rely on it surviving a reload.

## Choose how to serve a request

For plain HTML, use `use Nex` and render on each request. Public pages can opt into [static rendering and regeneration](/docs/static_rendering). The project in `examples/blog` demonstrates both modes. [Browse sample posts](/examples/blog) online.

For a JSON API, put the handler in `src/api/`. Read path and query parameters from `req.query` and submitted data from `req.body`. See [HTTP APIs](/docs/adv_api_guide).

Browse [all guides](/docs/index) or [compare the six examples](/#examples).
