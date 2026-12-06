# AI-Assisted Development (Vibe Coding)

Nex is not just a framework; it is an architectural protocol tailored for **Vibe Coding** (Intent-Driven Development). In Nex, AI is no longer just a code completer, but a feature builder.

## 1. Why Nex is AI's Best Partner?

### Locality of Behavior (LoB)
Nex enforces the coupling of logic and UI. Within a single `.ex` file, you can see the entirety of a feature:
*   `mount/1`: Where data comes from.
*   `render/1`: What the UI looks like.
*   `Action` functions: What the interaction logic is.
**Value to AI**: AI only needs to read the context of one file to generate or modify a complete feature, completely solving the "context loss" problem caused by jumping back and forth between Controllers, Routers, and Templates.

### Zero-Config Routing (File System Routing)
**Value to AI**: Paths are routes. AI doesn't need to guess how `routes.ex` is configured. As long as it writes code in `src/pages/users/[id].ex`, it is certain that the corresponding URL is `/users/123`. This certainty significantly reduces the probability of AI generating "hallucinated" routing code.

### Function Signature Standards (CRITICAL)
**Value to AI**: AI often confuses parameter signatures between Page Actions and API Handlers.
*   **Page Mount** (in `src/pages/`): Use `mount(req)` and read route parameters from `req.query`. Use `mount(_req)` when the request is unused.
*   **Page Action** (in `src/pages/`): Receives a **`Nex.Req` struct**. Read path and query params from `req.query`; read request body params from `req.body`.
    *   *Example*: `def add_item(req)` then `id = req.query["id"]`
*   **API Handler** (in `src/api/`): Also receives a **`Nex.Req` struct**.
    *   *Example*: `def get(req)`
Using the same request contract for Actions and API Handlers prevents the AI from generating stale or uncompilable code.

### State Management & One-Way Flow of Truth
AI should follow: **Receive Intent -> Mutate Store/DB -> Render latest state**.
*   **Nex.Store**: Server-side page state that resets on a full page load.
*   **Truth Flow**: Strictly avoid rendering UI directly based on request parameters; always use `Nex.Store.update` to update state before rendering the page.

### Real-time Streams & SSE Experience
When using **`Nex.stream/1`** for streaming responses (e.g., AI chat), the AI should always render an initial placeholder or "typing" state first to ensure immediate feedback.

---

## 2. AI Tool Best Practices (Unified Rule System)

Nex advocates for "Architecture as Rules." When you create a new project with `mix nex.new`, the framework automatically generates a set of core rule files to ensure that AI assistants follow Nex's design philosophy from the very first line of code.

### A. Core Rule Files
Every new project includes:
- `AGENTS.md` — a bootstrap file that tells AI tools where to load project rules
- `.agents/skills/nex-project/SKILL.md` — the canonical AI rule source for the project

### B. How to Use These Rules?
1.  **Canonical Source**: Treat `.agents/skills/nex-project/SKILL.md` as the project's canonical AI rule source.
2.  **Tools with Skill Discovery**: Agents that automatically discover `.agents/skills/` should load the `nex-project` skill before making changes.
3.  **Cross-Tool Bootstrap**: Use `AGENTS.md` as the entry point for tools that expect a root rule file or need a pointer to the project skill.
4.  **Manual Fallback**: If a tool does not auto-discover skills, open or paste `.agents/skills/nex-project/SKILL.md` directly.

---

## 3. Efficient Prompt Patterns

### Scenario 1: Creating a New Feature Page
> "Create a `counter.ex` under `src/pages`. Show a number in the center with plus/minus buttons below. Post to `/counter/inc` and `/counter/dec` using `hx-post`. Define `inc(_req)` and `dec(_req)` in the same module. Use `Nex.Store` to store the value."

### Scenario 2: Adding Complex Interaction
> "Add a delete button to each row of the current `user_list`. For a user detail page, set `hx-delete` to the full action URL, such as `/users/42/remove`. Read the ID from `req.query` and return `Nex.empty()` on success. Target the row with `hx-swap="outerHTML"` to remove it."

---

## 4. Common Pitfalls and AI Course Correction

When AI behaves as if it's writing traditional Phoenix or React, correct it promptly:

*   **Correction 1**: "Nex doesn't need a Router file; create files directly under `src/pages`."
*   **Correction 2**: "Do not introduce extra JavaScript libraries; prefer using the built-in HTMX."
*   **Correction 3**: "This is an API module; use `def get(req)`. For Page Actions, use `def action_name(req)` or `def action_name(_req)`."

Run `mix nex.check` after changing handlers or HTMX paths. Use `mix nex.check --json` for automation and `Nex.Test` for request-level assertions.

## 5. Conclusion

In Nex, your role is that of an **Architect** and **Intent Describer**. By leveraging Nex's architectural certainty, you can allow AI to release unprecedented productivity.
