#!/usr/bin/env bash
# Run against the selected Docker daemon. Requires Mix, Docker and curl.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nex-docker.XXXXXXXX")
image="nex-docker-test:$(basename "$tmp")"
cid=
cleanup() {
  local status=$?
  if [[ -n "$cid" ]]; then
    if (( status != 0 )); then docker logs --tail 80 "$cid" >&2 || true; fi
    docker rm -f "$cid" >/dev/null || true
  fi
  docker image rm "$image" >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker info >/dev/null
NEX_NEW_SKIP_DEPS=1 bash "$root/scripts/install_dev.sh" docker_demo --path "$tmp"
cd "$tmp/docker_demo"
docker build --build-context nex_source="$root" -t "$image" .
cid=$(docker run -d -p 127.0.0.1::4000 "$image")
url="http://$(docker port "$cid" 4000/tcp)"
for _ in {1..60}; do
  if curl --noproxy '*' -fs --max-time 2 "$url/" -o "$tmp/home"; then break; fi
  [[ $(docker inspect -f '{{.State.Running}}' "$cid") == true ]] || exit 1
  sleep 1
done

check_http() {
  local expected=$1 path=$2 content=$3 status
  shift 3
  status=$(curl --noproxy '*' -sS --max-time 10 -o "$tmp/body" -w '%{http_code}' "$url$path" "$@")
  if [[ "$status" != "$expected" ]] || ! grep -Fq "$content" "$tmp/body"; then
    echo "Unexpected response for $path (HTTP $status)" >&2
    head -c 500 "$tmp/body" >&2
    exit 1
  fi
  echo "HTTP $status $path matched '$content'"
}
check_http 200 / 'Nex + LiveView'
check_http 200 / 'data-phx-session='
check_http 200 / 'phx-click="increment"'
check_http 200 '/api/hello?name=Docker' 'Hello, Docker!'
check_http 201 /api/hello 'Hello, Release! Welcome to Nex.' \
  -H 'Content-Type: application/json' -d '{"name":"Release"}'
docker exec "$cid" sh -ec '
  test -x /app/bin/docker_demo
  test ! -e /app/src
  test ! -e /app/nex_core
  # Phoenix ships generator templates as runtime resources.
  sources=$(find /app -path "/app/lib/phoenix-*/priv/templates" -prune -o \
    -type f \( -name "*.ex" -o -name "mix.exs" \) -print)
  if [ -n "$sources" ]; then
    echo "Unexpected source files in release:" >&2
    echo "$sources" >&2
    exit 1
  fi
'
echo "Release verified without application source."
