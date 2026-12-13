# Launch Copy

This file contains launch copy for the Nex framework.

## Positioning

- **Nex** — An Elixir framework for server-rendered apps with Phoenix LiveView

## Nex

### X Post

Built a new Elixir framework for people who want server-rendered apps without SPA complexity.

With `Nex`, a page lives in a single Elixir file.

- file-based pages and APIs
- interactive pages with `use Nex.Page` and Phoenix LiveView
- SSE and WebSocket support
- examples and showcases in the repo

Repo: https://github.com/gofenix/nex

### X Thread Ideas

1. Why I wanted SSR without a large frontend stack
2. Why file-based routing and a small API surface matter
3. What Nex is great at: internal tools, indie products, live dashboards
4. What Nex is not trying to be: complex SPA framework, enterprise platform
5. Best examples to start with: counter, todos, dynamic routes

### Reddit Post

I have been building a minimalist Elixir framework called `Nex` for server-rendered apps with Phoenix LiveView.

The goal is simple: make it easier to ship real products without the ceremony of a large frontend stack or a huge framework surface area.

What it focuses on:

- file-based routing
- server-rendered HTML with HEEx
- LiveView events that update page state with a map
- JSON APIs, SSE, and WebSockets
- examples and larger showcases in the same repository

What it is not trying to do:

- replace Phoenix for every use case
- become an enterprise platform
- optimize for complex SPA-heavy apps

If you work in Elixir and like server-rendered HTML or LiveView, I would love feedback on the project structure, docs, and trade-offs.

Repo: https://github.com/gofenix/nex

### FAQ

- **Why not Phoenix?**
  Nex builds on Phoenix LiveView and adds file-based routing. In the counter example, a click calls an Elixir function that returns the updated count.
- **Is this production-ready?**
  The repository includes examples and showcases, but users should evaluate fit based on their own requirements.
- **Who is this for?**
  Indie products, internal tools, dashboards, and teams that want SSR with less ceremony.
- **Who is this not for?**
  Teams building complex SPA-first products or looking for a full enterprise platform.
