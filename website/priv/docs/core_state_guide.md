# State Management Depth

Nex provides a unique state management philosophy aimed at solving the "state explosion" problem in modern Web development. It provides distinct tools for different state lifecycles: `Nex.Store`, `Nex.Session`, `Nex.Cookie`, and `Nex.Flash`.

## 1. Layers of State

In a Nex application, state is typically divided into multiple layers:

| Dimension | Client State (Alpine/JS) | Page State (`Nex.Store`) | Session State (`Nex.Session`) | Persistent State (DB) |
| :--- | :--- | :--- | :--- | :--- |
| **Storage Location** | Browser Memory | Server Memory (ETS) | Server Memory (ETS) | Disk (PostgreSQL/Etc) |
| **Lifecycle** | During page load | Within Page ID lifecycle | Cross-page (until expiration or logout) | Permanent (until deleted) |
| **Use Case** | Menu toggles, instant previews | Shopping carts, temporary forms, search filters | User authentication (login status), preferences | User profiles, order data |
| **Sync Overhead** | 0 (Local) | Low (AJAX) | Low (AJAX/Navigation) | High (DB IO) |

*\*Note: Nex does not include client-side JS libraries by default. This layer is applicable only if you choose to include libraries like Alpine.js.*

## 2. Nex.Store Design Intent: Ephemeral State

`Nex.Store` is specifically designed for **Ephemeral State**.

### Why Choose Ephemeral?
In HTMX's interaction model, we often need to store data that is "longer than a request but shorter than a session." For example:
*   Data partially filled by a user in a multi-step form.
*   Current page sorting and filtering criteria.
*   Sidebar collapse state.

A full refresh creates a new page ID. The previous ETS entry remains until expiry or explicit cleanup. Keep `Nex.Store.update/3` callbacks pure because concurrent writes can cause retries.

## 3. Session, Cookies, and Flash

For state that *must* survive page reloads or navigations, Nex provides dedicated modules:

### `Nex.Session`
Used for storing cross-page state, most commonly authentication tokens and user preferences.
*   Backed by server-side ETS.
*   Identified by a signed, cryptographically secure cookie (`_nex_session`).
*   Requires `SECRET_KEY_BASE` environment variable in production.
```elixir
# Store user ID upon login
Nex.Session.put(:user_id, 123)

# Retrieve it in other routes
user_id = Nex.Session.get(:user_id)
```

### `Nex.Cookie`
Direct access to read and write HTTP cookies. Useful for client-side accessible preferences (like theme) or tracking.
```elixir
Nex.Cookie.put("theme", "dark", max_age: 86400 * 30)
```

### `Nex.Flash`

> **Unreleased** — The concurrent request protections described below are available in source only. Hex version 0.5.1 can lose a later message when an earlier request finishes.

Flash messages survive redirects, including HTMX redirects. The first successful server-rendered HTML page GET consumes them when the response is sent, even if the page never reads them. Each dynamic GET takes a snapshot before mounting the page. Repeated reads with `Nex.Flash.get/1` and `Nex.Flash.peek_all/0` see that snapshot plus writes made by the current request. Response cleanup removes only unchanged messages from the snapshot. A later write survives even if it repeats the same key and text. API responses, static and regenerated pages, assets, HEAD requests, and errors skip automatic consumption.

Call `Nex.Flash.pop_all/0` to take and clear all live messages immediately, even those written after the snapshot, including during a redirect. Use this atomic operation when concurrent requests compete for a message. Two overlapping renders can both read a message before either response is sent.

```elixir
# In your action
Nex.Flash.put(:success, "Profile updated")
Nex.redirect("/profile")

# In your layout or page
flash = Nex.Flash.pop_all()
```

## 4. ETS Implementation and Performance

By default, `Nex.Store` and `Nex.Session` use node-local ETS. Other nodes cannot read these entries, and restarting the node loses them.

*   **Concurrency**: ETS supports extremely high concurrent reads and writes, suitable for handling real-time interactions for a large number of users.
*   **Memory-Resident**: Data is stored in memory, providing extremely fast access.
*   **TTL Cleanup**:
    *   Every record has an `expires_at` timestamp.
    *   A background process periodically scans and deletes expired records to prevent memory leaks.
    *   **Page state**: Writes renew the page's expiry. Reads do not renew it.
    *   **Session state**: Reading an existing value or changing session state renews the server-side expiry. Only session changes renew the browser cookie.

### Sharing state across instances

To let any instance serve the next request, start each BEAM with a unique distributed node name. Configure the same authoritative node on every instance, including the owner. For example, add this child to your application supervisor on both `web1@host1` and `web2@host2`:

```elixir
{Nex.Server, app_module: MyApp, state_node: :web1@host1}
```

The same option works with `Nex.Supervisor` if you manage the listener separately. Omit it or pass `nil` for local ETS. Configure it at startup. Switching owners does not migrate existing rows.

* Use a trusted, private Erlang distribution network with matching distribution cookies, compatible node names and reachable hosts. Run the same application build, session settings and `SECRET_KEY_BASE` everywhere. The distribution cookie authenticates nodes. The signed browser cookie identifies the session.
* Page state follows the page ID. Session state and flash follow the signed session cookie. The owner holds both ETS tables and runs expiry cleanup. Remote operations use OTP `:erpc`. Keep `Store.update/3` and `Session.update/3` callbacks pure and independent of request process state. They execute on the owner and can retry after concurrent writes.
* An unavailable owner or a five-second RPC timeout raises an error. There is no local fallback. A timed-out write may still finish, so avoid blindly retrying increments.
* This provides no replication, automatic failover, durability or high availability. Restarting an ETS owner loses its table. Keep durable records in a database. Static page caches and other application state remain outside this mechanism.

## 5. Best Practices

### When to Use `Nex.Store`?
*   **Temporary Accumulation**: Like a shopping cart, where a user keeps adding items on the current page.
*   **Interaction Feedback**: Storing intermediate results after an asynchronous operation.
*   **Sharing Across Actions**: Passing context between different interaction functions on a single page.

### When to Use `Nex.Session`?
*   **Authentication**: Tracking if a user is logged in.
*   **Preferences**: Storing dark mode / light mode if it needs to apply site-wide.

### When **NOT** to Use In-Memory State?
*   **Sensitive Data**: Do not store passwords or highly sensitive secrets in the memory Store.
*   **Large Data Volumes**: Store and Session are suitable for metadata and small structures, not for storing hundreds of MBs of file content.
*   **Critical Persistence**: If data must exist after a user closes their browser (like a completed order), be sure to write it to the database.
