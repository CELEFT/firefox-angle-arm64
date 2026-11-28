#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

SRC_DIR=${FIREFOX_SRC_DIR:-$ROOT_DIR/firefox-src}
BUILD_JOBS=${BUILD_JOBS:-$(nproc)}
MOZCONFIG=${MOZCONFIG:-$ROOT_DIR/mozconfig}

"$ROOT_DIR/scripts/preflight.sh" --for-build

if [[ ! -x "$SRC_DIR/mach" ]]; then
  echo "ERROR: Firefox source is not prepared at $SRC_DIR" >&2
  echo "Run ./scripts/prepare.sh first." >&2
  exit 1
fi
if [[ ! -f "$MOZCONFIG" ]]; then
  echo "ERROR: mozconfig not found: $MOZCONFIG" >&2
  exit 1
fi
if [[ ! -f "$SRC_DIR/third_party/angle/libEGL_gn/moz.build" ]] ||
   ! grep -Fq 'CONFIG["OS_TARGET"] == "Linux"' \
     "$SRC_DIR/third_party/angle/libEGL_gn/moz.build"; then
  echo "ERROR: Linux ANGLE build files are missing." >&2
  echo "Run ./scripts/prepare.sh (which vendors ANGLE) first." >&2
  exit 1
fi

export MOZCONFIG
export MOZBUILD_STATE_PATH=${MOZBUILD_STATE_PATH:-$ROOT_DIR/.mozbuild}
export CCACHE_DIR=${CCACHE_DIR:-$ROOT_DIR/.ccache}
mkdir -p "$MOZBUILD_STATE_PATH" "$CCACHE_DIR"

echo "==> configuring Firefox"
(
  cd "$SRC_DIR"
  ./mach configure
)

echo "==> building Firefox with $BUILD_JOBS jobs"
(
  cd "$SRC_DIR"
  ./mach build -j "$BUILD_JOBS"
)

echo "==> Firefox build finished"
