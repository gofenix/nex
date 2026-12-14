# Counter

Run these commands from this directory and open http://localhost:4000.

```sh
mix deps.get
mix nex.dev
```

Use the two buttons to count up or down, including below zero.
Each tab has its own LiveView process. A fresh mount starts at zero.

In [the page](src/pages/index.ex), `mount()` supplies the initial count.
Each `phx-click` calls a function that returns the changed value.
Nex supplies the LiveView client and serves the styles locally.

Run `mix test` to exercise successive clicks over a real WebSocket.

## Docker

Build from the repository root to include the local framework and shared static files.

```sh
docker build -f examples/counter/Dockerfile -t nex-counter .
docker run --rm -p 4000:4000 -e SECRET_KEY_BASE="$(openssl rand -hex 48)" nex-counter
```
