#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

SRC_DIR=${FIREFOX_SRC_DIR:-$ROOT_DIR/firefox-src}
OBJ_DIR=${MOZ_OBJDIR:-$SRC_DIR/obj-arm64}
DIST_DIR=${DIST_DIR:-$OBJ_DIR/dist}
FIREFOX_TAG=${FIREFOX_TAG:-FIREFOX_161_0_RELEASE}
RUN_ID=${RUN_ID:-${GITHUB_RUN_NUMBER:-local}}
SAFE_TAG=${FIREFOX_TAG//\//-}

if [[ ! -x "$DIST_DIR/bin/firefox" ]]; then
  echo "ERROR: built Firefox not found at $DIST_DIR/bin/firefox" >&2
  echo "Run ./scripts/build.sh first." >&2
  exit 1
fi

mkdir -p artifacts
stage=$(mktemp -d "$ROOT_DIR/artifacts/.stage.XXXXXX")
file_list=
cleanup() {
  rm -rf -- "$stage"
  if [[ -n "$file_list" ]]; then
    rm -f -- "$file_list"
  fi
}
trap cleanup EXIT
mkdir -p "$stage/firefox"
cp -a "$DIST_DIR/." "$stage/firefox/"
cp "$ROOT_DIR/README.md" "$stage/README.md"
if [[ -f "$ROOT_DIR/build/source-info.txt" ]]; then
  cp "$ROOT_DIR/build/source-info.txt" "$stage/source-info.txt"
fi

archive="artifacts/firefox-angle-arm64-${SAFE_TAG}-${RUN_ID}.tar.xz"
echo "==> creating $archive"
tar -C "$stage" -cJf "$archive" .
file_list=$(mktemp)
(
  cd artifacts
  find . -maxdepth 1 -type f ! -name 'SHA256SUMS*' -printf '%f\0' \
    | sort -z > "$file_list"
  xargs -0 -r sha256sum < "$file_list" > SHA256SUMS
)
echo "==> packaged: $ROOT_DIR/$archive"
