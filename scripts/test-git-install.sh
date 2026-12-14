#!/usr/bin/env bash
# Test the README against this checkout, including changes not yet on GitHub.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d /tmp/nex-git.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
unset MIX_ENV MIX_BUILD_PATH MIX_DEPS_PATH MIX_PATH MIX_EXS NEX_CHECKOUT NEX_NEW_SKIP_DEPS HEX_API_KEY
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_PARAMETERS
unset DATABASE_URL DATABASE_SSL RELEASE_NAME SECRET_KEY_BASE
archives=${MIX_ARCHIVES:-${MIX_HOME:-$HOME/.mix}/archives}
export MIX_ARCHIVES="$tmp/archives"
mkdir "$MIX_ARCHIVES"
cp -R "$archives"/hex-* "$MIX_ARCHIVES/"

# Build an independent repository so neither the user's index nor Git settings change.
cd "$tmp"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
git init -q -b main snapshot
python3 - "$root" <<'PY'
import shutil, subprocess, sys
from pathlib import Path
root = Path(sys.argv[1])
files = subprocess.check_output(["git", "ls-files", "-z", "--cached", "--others",
                                 "--exclude-standard", "--", "installer", "framework", "nex_base"], cwd=root)
for name in files.decode().split("\0"):
    if (root / name).is_file():
        dst = Path("snapshot") / name
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(root / name, dst, follow_symlinks=False)
PY
git -C snapshot add -f .
git -C snapshot -c user.name=Nex -c user.email=ci@example.org commit -qm snapshot
revision=$(git -C snapshot rev-parse HEAD)
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file://$tmp/snapshot.insteadOf"
export GIT_CONFIG_VALUE_0=https://github.com/gofenix/nex.git
mix archive.install git https://github.com/gofenix/nex.git branch main --sparse installer --force

for starter in basic saas; do
  mkdir "$tmp/$starter"
  cd "$tmp/$starter"
  if [[ "$starter" == basic ]]; then
    mix nex.new my_app
  else
    mix nex.new my_app --starter saas
  fi
  cd my_app
  elixir -e '
    [starter, revision] = System.argv()
    Mix.start()
    lock = Mix.Dep.Lock.read("mix.lock")
    for {dep, path} <- [nex_core: "framework", nex_base: "nex_base"],
        dep == :nex_core or starter == "saas" do
      {:git, "https://github.com/gofenix/nex.git", ^revision, opts} = Map.fetch!(lock, dep)
      true = opts[:branch] == "main" and opts[:sparse] == path
    end
  ' "$starter" "$revision"
  mix test --warnings-as-errors
  mix compile --warnings-as-errors
  python3 - "$starter" <<'PY'
import json, os, signal, subprocess, sys, time, urllib.request
from pathlib import Path

starter = sys.argv[1]
signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
with open("server.log", "w") as log:
    proc = subprocess.Popen(["mix", "nex.dev", "--host", "127.0.0.1", "--port", "0"],
                            stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
try:
    for _ in range(120):
        output = Path("server.log").read_text()
        if "URL: http://127.0.0.1:" in output:
            break
        if proc.poll() is not None:
            sys.exit(output)
        time.sleep(.25)
    else:
        sys.exit("Server startup timed out\n" + output)
    url = output.split("URL: ", 1)[1].split()[0]
    def get(path):
        with urllib.request.urlopen(url + path, timeout=10) as res:
            return res.read().decode()
    if starter == "basic":
        if 'phx-click="increment"' not in get("/") or json.loads(get("/api/hello?name=Git"))["message"] != "Hello, Git!":
            sys.exit("Unexpected counter or greeting")
    else:
        if "Projects and tasks in one place" not in get("/") or json.loads(get("/api/health"))["database"] != "ready":
            sys.exit("Unexpected dashboard or database status")
    print(f"{starter}: Git installation, tests and HTTP passed")
finally:
    if proc.poll() is None:
        os.killpg(proc.pid, signal.SIGTERM)
        try:
            proc.wait(timeout=15)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait()
            raise
PY
done
