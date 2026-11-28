#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

if [[ "${VENDOR_ANGLE:-1}" == "0" ]]; then
  echo "==> ANGLE vendoring disabled by VENDOR_ANGLE=0"
  exit 0
fi

SRC_DIR=${FIREFOX_SRC_DIR:-$ROOT_DIR/firefox-src}
MOZ_YAML="$SRC_DIR/gfx/angle/moz.yaml"
if [[ ! -f "$MOZ_YAML" ]]; then
  echo "ERROR: ANGLE manifest not found: $MOZ_YAML" >&2
  exit 1
fi

ANGLE_REVISION=${ANGLE_REVISION:-}
if [[ -z "$ANGLE_REVISION" ]]; then
  ANGLE_REVISION=$(python3 - "$MOZ_YAML" <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"^\s*revision:\s*([0-9a-f]{40})\s*$", text, re.MULTILINE)
if not match:
    raise SystemExit("could not parse ANGLE revision from moz.yaml")
print(match.group(1))
PY
  )
fi
if [[ ! "$ANGLE_REVISION" =~ ^[0-9a-f]{40}$ ]]; then
  echo "ERROR: invalid ANGLE revision: $ANGLE_REVISION" >&2
  exit 1
fi

if [[ ! -x "$SRC_DIR/mach" ]]; then
  echo "ERROR: Firefox source is not prepared at $SRC_DIR" >&2
  exit 1
fi

export MOZBUILD_STATE_PATH=${MOZBUILD_STATE_PATH:-$ROOT_DIR/.mozbuild}
mkdir -p "$MOZBUILD_STATE_PATH"

echo "==> vendoring ANGLE $ANGLE_REVISION for the Linux ARM64 Vulkan config"
(
  cd "$SRC_DIR"
  ./mach vendor --force --ignore-modified -r "$ANGLE_REVISION" \
    gfx/angle/moz.yaml
)

# Fail early if the Linux build graph was not generated. The build otherwise
# silently produces a Firefox without the ANGLE shared libraries.
if ! grep -Fq 'CONFIG["OS_TARGET"] == "Linux"' \
    "$SRC_DIR/third_party/angle/libEGL_gn/moz.build"; then
  echo "ERROR: generated libEGL_gn/moz.build has no Linux block" >&2
  exit 1
fi
if ! grep -Fq 'SHARED_LIBRARY_NAME = "EGL_angle"' \
    "$SRC_DIR/third_party/angle/libEGL_gn/moz.build"; then
  echo "ERROR: generated libEGL_gn/moz.build does not use the EGL_angle name" >&2
  exit 1
fi
if ! grep -Fq 'SHARED_LIBRARY_NAME = "GLESv2_angle"' \
    "$SRC_DIR/third_party/angle/libGLESv2_gn/moz.build"; then
  echo "ERROR: generated libGLESv2_gn/moz.build does not use the GLESv2_angle name" >&2
  exit 1
fi

echo "==> ANGLE Linux ARM64 Vulkan build files generated successfully"
