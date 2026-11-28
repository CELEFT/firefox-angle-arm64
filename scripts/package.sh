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

copy_angle_library() {
  local name=$1
  local found
  found=$(find "$DIST_DIR" "$OBJ_DIR" \( -type f -o -type l \) \
    -name "$name*" -print -quit 2>/dev/null || true)
  if [[ -z "$found" ]]; then
    echo "ERROR: built ANGLE library not found: $name" >&2
    echo "The Firefox build did not produce the expected Linux ANGLE targets." >&2
    exit 1
  fi
  echo "==> including $(basename -- "$found") as $name"
  cp -L "$found" "$stage/firefox/$name"
}
copy_angle_library libEGL_angle.so
copy_angle_library libGLESv2_angle.so

cat > "$stage/firefox/firefox-angle" <<'LAUNCHER'
#!/usr/bin/env bash
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
export MOZ_WEBGL_ANGLE=1
export ANGLE_DEFAULT_PLATFORM=vulkan
export LD_LIBRARY_PATH="$here${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
if [[ -z "${MOZ_X11_EGL:-}" ]]; then
  export MOZ_X11_EGL=1
fi
exec "$here/firefox" "$@"
LAUNCHER
chmod +x "$stage/firefox/firefox-angle"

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
