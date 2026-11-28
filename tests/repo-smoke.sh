#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

"$ROOT_DIR/scripts/preflight.sh"
grep -Fq 'ANGLE Vulkan' README.md
grep -Fq 'WebRender' docs/firefox-161-angle-vulkan-design.md

if "$ROOT_DIR/scripts/preflight.sh" --for-build >/tmp/firefox-angle-preflight-build.log 2>&1; then
  echo "ERROR: --for-build unexpectedly passed without patch files" >&2
  exit 1
fi
grep -Fq 'no patches/*.patch found' /tmp/firefox-angle-preflight-build.log

echo "OK: repository smoke test passed"
