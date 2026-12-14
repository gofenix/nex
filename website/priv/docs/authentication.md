# Authentication

Run the project in `examples/dashboard` to explore its HTTP sign-in flow, route checks and SQLite tables. The [online dashboard](/examples/dashboard) demonstrates project and task management without real accounts.

## Sign in over HTTP

1. A browser submits the login form to `POST /api/login`.
2. The API checks `Nex.CSRF.validate(req)` before reading credentials from `req.body`. Cookie-authenticated API writes need this explicit check.
3. After verifying credentials, the handler clears any previous session and stores the user ID in a new session. The HTTP response can set the cookie.
4. The redirected request reads the session ID and loads the current user.

The success path in a `use Nex` handler looks like this.

```elixir
defp sign_in(user) do
  Session.clear()
  Session.put(:user_id, user["id"])
  Flash.put(:success, "Welcome back.")
  Nex.redirect("/dashboard")
end
```

## Protect reads and writes

Register a Plug in `Nex.Config.configure(plugs: [MyApp.Plugs.RequireAuth])`. In the plug, allow public paths and authentication endpoints. Halt unauthorized requests after sending a redirect or a 401 response. Scope every database query to the authenticated account.

LiveView events use an existing socket. The HTTP middleware does not run again for each event. Verify the current session on connected mount and recheck permissions before sensitive reads and writes. Treat form fields and route parameters as untrusted.

## Sign out

Submit a CSRF-checked HTTP POST. Call `Session.clear()`, then put a success message in the fresh anonymous session and redirect. For a working example see `examples/dashboard/src/api/logout.ex`. Read [sessions and flash](/docs/core_state_guide) for message lifetime and [deployment](/docs/tutorial_06_deployment) for the signing secret.
