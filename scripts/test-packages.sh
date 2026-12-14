#!/usr/bin/env bash
# Test unpublished Hex artifacts. Requires Mix with Hex and Python 3.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d /tmp/nex-packages.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
unset NEX_CHECKOUT MIX_BUILD_PATH MIX_DEPS_PATH MIX_PATH MIX_EXS HEX_API_KEY
export MIX_ENV=prod NEX_NEW_SKIP_DEPS=1
archives=${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives}
export MIX_ARCHIVES="$tmp/archives"
mkdir "$MIX_ARCHIVES" "$tmp/build"
cp -R "$archives"/hex-* "$MIX_ARCHIVES/"
cd "$tmp/build"

pack() {
  (cd "$root/$1" && mix hex.build --output "$tmp/build/$2.tar")
  python3 - "$2" <<'PY'
import sys, tarfile
from pathlib import Path
dest = Path(sys.argv[1])
with tarfile.open(dest.with_suffix(".tar")) as package, \
     tarfile.open(fileobj=package.extractfile("contents.tar.gz"), mode="r:gz") as files:
    for member in files:
        path = dest / member.name
        if not path.is_relative_to(dest) or ".." in path.parts:
            sys.exit(f"Unsafe path: {path}")
        if member.isdir():
            continue
        if not member.isfile():
            sys.exit(f"Unexpected archive entry: {path}")
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as out:
            out.write(files.extractfile(member).read())
PY
}

pack installer nex_new
pack framework framework
pack nex_base nex_base
(cd nex_new && mix archive.build && mix archive.install --force ./nex_new-*.ez)

if [[ $(cat "$root/installer/VERSION") == 0.5.1 ]]; then
  if (cd "$root" && mix nex.new unsupported --path "$tmp") > "$tmp/guard.log" 2>&1; then
    echo 'Expected this development archive to reject the incompatible Hex version.' >&2
    exit 1
  fi
  grep -F -- '--local PATH' "$tmp/guard.log"
  test ! -e "$tmp/unsupported"
fi

for starter in basic saas; do
  app="package_$starter"
  mix nex.new "$app" --starter "$starter" --local "$PWD"
  (
    cd "$app"
    mix deps.get --only prod
    mix compile
    mix 'do' loadpaths --no-compile + nex.check --json > check.json
    mix nex.build
    mix 'do' loadpaths --no-compile + nex.routes --json > routes.json
    python3 - "$starter" <<'PY'
import json, sys
check, routes = [json.load(open(name + ".json")) for name in ("check", "routes")]
api = "/api/hello" if sys.argv[1] == "basic" else "/api/health"
for group in check["routes"].values():
    for route in group:
        route["file"] = route["file"].removeprefix("src/")
    group.sort(key=lambda r: r["path"])
for group in routes["routes"].values():
    group.sort(key=lambda r: r["path"])
if (any(r["ok"] is not True or r["issues"] for r in (check, routes))
    or check["routes"] != routes["routes"]
    or "/" not in [r["path"] for r in routes["routes"]["pages"]]
    or api not in [r["path"] for r in routes["routes"]["api"]]):
    sys.exit(f"Unexpected check or manifest: {check} {routes}")
PY
    mix release --path "$tmp/$app"
    elixir -e '
      [file] = System.argv()
      {:ok, [{:release, _, _, apps}]} = :file.consult(String.to_charlist(file))
      case List.keyfind(apps, :mnesia, 0) do
        nil -> :ok
        entry when elem(entry, 2) in [:load, :none] -> :ok
        entry -> raise "Default release starts Mnesia: #{inspect(entry)}"
      end
      IO.puts("#{Path.basename(file)}: Mnesia does not start by default")
    ' "$tmp/$app/releases/"*/"$app.rel"
  )
done
cd "$tmp"
rm -rf build
python3 - <<'PY'
import http.client, json, os, secrets, signal, socket, subprocess, sys, time
from pathlib import Path

signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
host = "127.0.0.1"
for app, marker in [("package_basic", "Nex + LiveView"), ("package_saas", "Projects and tasks in one place")]:
    with socket.socket() as sock:
        sock.bind((host, 0))
        port = sock.getsockname()[1]
    env = dict(os.environ, PORT=str(port), HOST=host, SECRET_KEY_BASE=secrets.token_hex(32),
               DATABASE_URL="sqlite://db/test.db", DATABASE_SSL="false", RELEASE_DISTRIBUTION="none")
    if any((Path(app) / p).exists() for p in ("src", "mix.exs", "deps")):
        sys.exit(f"{app}: unexpected source in release")
    proc = subprocess.Popen([f"bin/{app}", "start"], cwd=app, env=env, start_new_session=True)
    try:
        for _ in range(120):
            if proc.poll() is not None:
                sys.exit(f"{app} exited during startup")
            with socket.socket() as sock:
                if sock.connect_ex((host, port)) == 0:
                    break
            time.sleep(.25)
        else:
            sys.exit(f"{app} startup timed out")

        def get(path, *, javascript=False, binary=False):
            conn = http.client.HTTPConnection(host, port, timeout=10)
            try:
                conn.request("GET", path)
                res = conn.getresponse()
                body = res.read()
                if not binary:
                    body = body.decode()
                if res.status != 200:
                    sys.exit(f"{app} {path}: HTTP {res.status}: {body[:300]}")
                if javascript and res.headers.get_content_type() != "application/javascript":
                    sys.exit(f"{app} {path}: unexpected JavaScript content type")
                return body
            finally:
                conn.close()

        home = get("/")
        if marker not in home:
            sys.exit(f"{app}: incorrect home page")
        if "/static/nex.css" not in home or "cdn." in home:
            sys.exit(f"{app}: stylesheet must be local")
        for path in ("nex.css", "fonts/Geist-Variable.woff2", "fonts/GeistMono-Variable.woff2"):
            asset, = Path(app).glob(f"lib/{app}-*/priv/static/{path}")
            if not asset.stat().st_size or get("/static/" + path, binary=True) != asset.read_bytes():
                sys.exit(f"{app}: missing or invalid static asset {path}")
        if app == "package_basic":
            for token in ('data-phx-session=', 'phx-click="increment"', 'name="csrf-token"',
                          'src="/nex/phoenix.js"', 'src="/nex/live_view.js"', 'src="/nex/live.js"'):
                if token not in home:
                    sys.exit(f"{app}: missing LiveView markup: {token}")
            for path, dep in [("/nex/phoenix.js", "phoenix"), ("/nex/live_view.js", "phoenix_live_view")]:
                asset, = Path(app).glob(f"lib/{dep}-*/priv/static/{dep}.min.js")
                body = get(path, javascript=True)
                if not body or body.encode() != asset.read_bytes():
                    sys.exit(f"{app} {path}: response differs from {asset}")
            bootstrap = get("/nex/live.js", javascript=True)
            if 'new LiveView.LiveSocket("/nex/live"' not in bootstrap or "socket.connect()" not in bootstrap:
                sys.exit(f"{app}: invalid LiveView bootstrap")
            if json.loads(get("/api/hello?name=Hex"))["message"] != "Hello, Hex!":
                sys.exit("Incorrect greeting")
        elif json.loads(get("/api/health")) != {"ok": True, "service": app, "database": "ready"}:
            sys.exit("Incorrect database health")
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                proc.wait()
                raise
    with socket.socket() as sock:
        if proc.returncode != 0 or sock.connect_ex((host, port)) == 0:
            sys.exit(f"{app}: unclean shutdown (exit {proc.returncode}, port {port})")
    print(f"{app}: release, HTTP and shutdown passed")
PY
