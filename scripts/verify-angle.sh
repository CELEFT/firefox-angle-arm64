#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

DIST_DIR=${1:-${FIREFOX_SRC_DIR:-$ROOT_DIR/firefox-src}/obj-arm64/dist}
if [[ ! -x "$DIST_DIR/bin/firefox" ]]; then
  echo "ERROR: Firefox binary not found under $DIST_DIR" >&2
  exit 1
fi

mapfile -t egl_libs < <(find "$DIST_DIR" -type f -name 'libEGL_angle.so*' -print | sort)
mapfile -t gles_libs < <(find "$DIST_DIR" -type f -name 'libGLESv2_angle.so*' -print | sort)

if (( ${#egl_libs[@]} == 0 )); then
  echo "ERROR: packaged libEGL_angle.so was not found under $DIST_DIR" >&2
  echo "This usually means the ANGLE patch set did not package the runtime libraries." >&2
  exit 1
fi
if (( ${#gles_libs[@]} == 0 )); then
  echo "ERROR: packaged libGLESv2_angle.so was not found under $DIST_DIR" >&2
  exit 1
fi

printf '==> Firefox binary: %s\n' "$DIST_DIR/bin/firefox"
if [[ -x "$DIST_DIR/firefox-angle" ]]; then
  printf '==> ANGLE launcher: %s\n' "$DIST_DIR/firefox-angle"
else
  printf '%s\n' '==> ANGLE launcher: not present (raw dist check)'
fi
printf '==> ANGLE EGL libraries:\n'
printf '    %s\n' "${egl_libs[@]}"
printf '==> ANGLE GLES libraries:\n'
printf '    %s\n' "${gles_libs[@]}"

if ! command -v file >/dev/null 2>&1; then
  echo "ERROR: file(1) is required to verify ELF artifacts" >&2
  exit 1
fi

for lib in "${egl_libs[@]}" "${gles_libs[@]}"; do
  description=$(file -b "$lib")
  printf '    %s: %s\n' "$lib" "$description"
  if [[ "$description" != *ELF* ]]; then
    echo "ERROR: ANGLE runtime is not an ELF file: $lib" >&2
    exit 1
  fi
done

cat <<'MSG'

Static ANGLE runtime checks passed.

Runtime acceptance still requires a real ARM64/X11/Turnip device:
  1. ANGLE EGL initialization
  2. ANGLE Vulkan backend initialization
  3. Vulkan PhysicalDevice reports Adreno 735 / Turnip
  4. GLES 2.0 / 3.0 / 3.1 contexts
  5. X11 window surface + SwapBuffers
  6. Firefox about:support shows the ANGLE Vulkan renderer
  7. WebGL 1/2 smoke test
  8. WebGL Aquarium endurance test
MSG
