# Frequently Asked Questions (FAQ)

## 1. Routing and Access

### Q: Why is my new file not taking effect?
**A**: Ensure the file is located in the `src/pages/` or `src/api/` directory and has the `.ex` extension. In development mode, Nex automatically scans for new files, but if there's a compilation error, the route might not be registered. Please check the terminal output.

### Q: What if dynamic route `[id].ex` and static route `new.ex` conflict?
**A**: Nex prioritizes static paths. Visiting `/users/new` will match `new.ex`, while visiting `/users/123` will match `[id].ex`.

## 2. Interaction and Response

### Q: Why is my `hx-post` button click not responding?
**A**:
1.  Check the browser console for CSRF validation failure (403) errors. Nex auto-injects CSRF tokens — make sure you haven't removed the `<head>` or `<body>` tags from your layout.
2.  Ensure your layout includes the HTMX CDN script (e.g., `<script src="https://unpkg.com/htmx.org@2"></script>`).
3.  Verify that the URL includes the page path and the Action name. On `/todos`, `hx-post="/todos/add"` corresponds to `def add(req)` or `def add(_req)` in the todos page module.

### Q: The response returned, but the page didn't update?
**A**: Check whether `hx-target` matches an existing element. An HTMX response with `Nex.empty()` clears the target content on an inner swap, removes the element on an outer swap, and preserves it with `hx-swap="none"`.

## 3. State Management (Nex.Store)

### Q: Why is my shopping cart empty after refreshing the page?
**A**: This is the design intent of **Nex.Store**. State is bound to the `page_id`, and a full page refresh generates a new ID. If you need persistent storage, please use a database.

### Q: Does `Nex.Store` cause memory overflow?
**A**: No. Nex has a built-in TTL (Time To Live) cleanup mechanism; state automatically expires after 1 hour by default. Additionally, a background process performs a full scan every 5 minutes.

## 4. Deployment and Environment

### Q: How do I set keys in production?
**A**: Set the environment variable `SECRET_KEY_BASE`. You can generate a sufficiently long random string using `mix phx.gen.secret`.

### Q: Is HTTPS supported?
**A**: Nex focuses on Web logic. In production, we recommend placing Nginx or Caddy in front of Nex to handle SSL/TLS certificates.
