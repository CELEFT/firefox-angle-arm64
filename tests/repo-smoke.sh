#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

"$ROOT_DIR/scripts/preflight.sh"
grep -Fq 'ANGLE Vulkan' README.md
grep -Fq 'WebRender' docs/firefox-161-angle-vulkan-design.md

mapfile -t patch_files < <(find patches -maxdepth 1 -type f -name '*.patch' | sort)
if (( ${#patch_files[@]} < 3 )); then
  echo "ERROR: expected at least three Firefox-side patches" >&2
  exit 1
fi
grep -Fq 'MOZ_WEBGL_ANGLE' patches/0003-webgl-angle-provider.patch
grep -Fq 'LOCAL_EGL_PLATFORM_ANGLE_TYPE_VULKAN_ANGLE' \
  patches/0002-gecko-isolated-angle-loader.patch
grep -Fq '0020-angle-gn-legacy-allowlist.patch' \
  patches/0001-angle-linux-vulkan-build.patch

set +e
"$ROOT_DIR/scripts/preflight.sh" --for-build >/tmp/firefox-angle-preflight-build.log 2>&1
build_rc=$?
set -e
grep -Fq "found ${#patch_files[@]} patch file(s)" \
  /tmp/firefox-angle-preflight-build.log
if command -v hg >/dev/null 2>&1 && command -v file >/dev/null 2>&1; then
  if (( build_rc != 0 )); then
    cat /tmp/firefox-angle-preflight-build.log >&2
    exit 1
  fi
fi

echo "OK: repository smoke test passed with ${#patch_files[@]} patch files"
