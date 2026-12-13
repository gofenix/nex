# AI-assisted development

Give your coding assistant the generated `AGENTS.md` and `.agents/skills/nex-project/SKILL.md`. Specify the route, rendering mode, state lifetime and acceptance criteria.

## Example request

> Create an interactive counter at /counter in src/pages/counter.ex using Nex.Page. Start at zero, handle increment and reset with literal phx-click bindings and return map patches. Verify two browser tabs count independently.

## Review the result

- Check that `mount()` or `mount(req)` returns a map and performs no writes. LiveView mounts again on connection.
- Check that `render()` uses implicit HEEx assigns. Register events emitted by external components with `events [:name]`.
- Validate event parameters and check permissions before writes. Keep HTTP form handlers on plain SSR pages and read API input from `Nex.Req`.
- Run `mix nex.check` and `mix test`. Exercise connected interactions in a browser, including invalid submissions and reloads.
