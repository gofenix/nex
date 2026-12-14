#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

EXAMPLES=()

while IFS= read -r project; do
  EXAMPLES+=("$project")
done < <(elixir "$ROOT_DIR/scripts/examples_catalog.exs" test-paths)

if [ "${#EXAMPLES[@]}" -eq 0 ]; then
  echo "No testable examples were found in examples/catalog.exs."
  exit 1
fi

echo "=== Running example-owned tests ==="

for project in "${EXAMPLES[@]}"; do
  echo ""
  echo "=== Testing $project ==="
  (
    cd "$ROOT_DIR/$project"
    mix deps.get
    mix test
  )
done

echo ""
echo "=== Testing SSE and LiveView over HTTP ==="
(
  cd "$ROOT_DIR/framework"
  MIX_ENV=test mix deps.get --only test
  mix test test/nex/live_endpoint_test.exs
)

echo "=== All example tests passed ==="
