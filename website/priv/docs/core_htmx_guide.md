# Declarative Interaction and Core Protocol

Nex's core competitiveness lies in its deep and seamless integration with declarative tools like HTMX. Nex is not just a backend returning HTML; it extends the underlying interaction through a private protocol, providing automated security and state management.

## 1. Why Bet on Declarative Interaction?

In mainstream Web development, frontend state management and API synchronization consume a massive amount of effort. We believe:
*   **Locality of Behavior (LoB)**: Interaction logic should be written directly on HTML elements.
*   **Server-Driven**: Complex business state should remain on the server, with the frontend only responsible for rendering and triggering actions.
*   **Eliminating Glue Code**: Defining asynchronous behavior directly through HTML attributes eliminates thousands of lines of JavaScript boilerplate code.

## 2. Automatic Security Protection (CSRF)

Nex validates CSRF tokens on state-changing Page Action requests.

### Automated Process
1.  **Token Generation**: Every time a page is initially rendered, Nex generates a signed CSRF token for the page.
2.  **Meta Tag Injection**: Nex automatically injects `<meta name="csrf-token" content="...">` into `</head>` on every page render.
3.  **Script Injection**: Nex automatically injects a lightweight JS snippet that listens for all HTMX requests (`htmx:configRequest` event) and puts the Token in the `X-CSRF-Token` request header.
4.  **Form fields**: During full page rendering, Nex adds hidden `_csrf_token` and `_nex_page_id` inputs to local write forms, including ordinary POST forms. Use relative URLs. Absolute and protocol-relative targets skip injection.
5.  **Server Validation**: Nex's handler automatically intercepts and validates the token from the request header or the form body. If validation fails, the request is rejected (403 Forbidden).

The Page Action reads the page ID from the header or form and removes `_nex_page_id` from `req.body` before calling your function.

## 3. State Isolation (Page ID)

To allow `Nex.Store` to distinguish between different page instances, Nex introduced the `page_id` concept.

*   **Uniqueness**: Every full page load gets a new `page_id`.
*   **Automatic Transfer**: Injected JS scripts automatically put the current page's `page_id` in the `X-Nex-Page-Id` request header.
*   **Purpose**: The server uses this ID to isolate storage space in ETS, ensuring a shopping cart in tab A doesn't affect tab B.

## 4. Inspect HTMX Requests

Page mounts, actions, and API handlers receive a `Nex.Req`. Use `Nex.HTMX.request?/1` and `Nex.HTMX.boosted?/1` to identify HTMX and boosted requests. Use `target/1`, `trigger_name/1`, `trigger_id/1`, and `current_url/1` from the same module to read the corresponding request headers.

## 5. Build HTMX Responses

Return rendered HEEx or a `Nex.Response` from your action. Wrap an HTML string with `Nex.html/1`. Redirects and refreshes use HTMX response headers on HTMX requests and ordinary redirects for other clients. `Nex.empty()` sends an empty HTML body with status 200. The chosen swap determines what happens to the target.

The `Nex.HTMX` response helpers accept a response, a rendered HEEx fragment, or an HTML string:

- `push_url/2` and `replace_url/2` update browser history.
- `trigger/3`, `trigger_after_swap/3`, and `trigger_after_settle/3` emit client events with optional details.
- `retarget/2` and `reswap/2` set the target selector and swap style.

```elixir
def clear_notice(_req) do
  Nex.empty()
  |> Nex.HTMX.retarget("#notice")
  |> Nex.HTMX.reswap("outerHTML")
  |> Nex.HTMX.trigger_after_swap("notice-cleared")
end
```

Use `Nex.header/3` for additional response headers. See the [Action routing guide](/docs/core_action_guide) for explicit paths and response constructors.

## 6. Navigate with ordinary links

Place the navigation and any persistent controls in the shared `_app.ex` layout.
Keep a real `href` so links still work without JavaScript.

```html
<nav hx-boost="true">
  <a href="/">Home</a>
  <a href="/projects">Projects</a>
</nav>
<audio id="player" hx-preserve="true" controls src="/static/music.mp3"></audio>
```

Boosted links update browser history. HTMX keeps the player during swaps when
the next document contains a matching element with the same stable ID.
History restoration can reuse a cached snapshot or request a fresh page.
A newly rendered page gets a new `page_id`. Preserving a DOM element does
not preserve `Nex.Store` across page IDs. Use `Nex.Session` for state that
must survive navigation.

### Optional link helper and prefetching

The imported `<.link>` component renders a standard anchor. Root-relative links use
HTMX boosting. External links keep native navigation. Prefetching is off by default.

```heex
<.link href="/account">Account</.link>
<.link href="/gallery" prefetch={true}>Gallery</.link>
<.link href="/photos" prefetch={["/static/hero.svg"]}>Photos</.link>
```

With `prefetch={true}`, hovering or keyboard-focusing a root-relative link to
a public static or ISR page sends a same-origin GET without credentials or
redirects. Nex skips links with a query or fragment. Overlapping requests
for the same URL share one fetch. A later hover can retry a failed fetch or
refresh an expired ISR entry.

The server handles `X-Nex-Prefetch: true` by preparing the public HTML and
recording where to insert the page ID and CSRF token, then returns 204.
This cache lives on the serving node and has one entry per warmed build path.
Clicks still make a normal HTMX request through middleware. Nex checks ISR
freshness again, fills in fresh credentials, and sends the full HTML. Another
node or a cold cache can serve the same request without a previous hover.
During a concurrent rebuild or a regeneration failure, normal ISR rules
apply and readers may see the last successful version.

Middleware runs on both requests, so keep GET processing free of side effects.
Development previews skip warming. Personalized pages do not get prefetch hints.

A list of public paths instead emits browser preload hints for images, CSS,
or JavaScript under `/static/`. Use this for assets the next page needs immediately.

During full-body boosted navigation Nex synchronizes the CSRF token, description,
Open Graph metadata and canonical URL. HTMX manages the title and history.
A cached history entry restores its original page ID. Keep sensitive pages out
of the HTMX history cache with `hx-history="false"`.
