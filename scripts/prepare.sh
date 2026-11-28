#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

FIREFOX_REPO=${FIREFOX_REPO:-https://hg.mozilla.org/mozilla-unified}
FIREFOX_TAG=${FIREFOX_TAG:-FIREFOX_161_0_RELEASE}
SRC_DIR=${FIREFOX_SRC_DIR:-$ROOT_DIR/firefox-src}
PATCH_STRIP=${PATCH_STRIP:-1}

"$ROOT_DIR/scripts/preflight.sh" --for-build

export HGPLAIN=1
export HGENCODING=UTF-8
hg_cmd=(hg --config ui.interactive=False)

if [[ -e "$SRC_DIR" && ! -d "$SRC_DIR/.hg" ]]; then
  echo "ERROR: source path exists but is not a Mercurial checkout: $SRC_DIR" >&2
  echo "Remove it or choose another FIREFOX_SRC_DIR." >&2
  exit 2
fi

if [[ ! -d "$SRC_DIR/.hg" ]]; then
  echo "==> cloning Firefox source"
  mkdir -p "$(dirname -- "$SRC_DIR")"
  "${hg_cmd[@]}" clone --noupdate "$FIREFOX_REPO" "$SRC_DIR"
else
  echo "==> updating cached Firefox source"
  "${hg_cmd[@]}" -R "$SRC_DIR" pull "$FIREFOX_REPO"
fi

if ! "${hg_cmd[@]}" -R "$SRC_DIR" log -r "$FIREFOX_TAG" -T '{node}\n' >/dev/null 2>&1; then
  echo "ERROR: Firefox tag not found: $FIREFOX_TAG" >&2
  echo "Recent tags in $FIREFOX_REPO:" >&2
  "${hg_cmd[@]}" -R "$SRC_DIR" tags -T '{tag}\n' 2>/dev/null | tail -20 >&2 || true
  exit 2
fi

echo "==> checking out $FIREFOX_TAG"
"${hg_cmd[@]}" -R "$SRC_DIR" update --clean --rev "$FIREFOX_TAG"

# The source cache can contain files created by a previous patch application.
# Mercurial does not remove unknown files on update --clean, so remove them
# before applying the patch set again.
while IFS= read -r -d '' unknown_path; do
  rm -f -- "$SRC_DIR/$unknown_path"
done < <("${hg_cmd[@]}" -R "$SRC_DIR" status --unknown --no-status --print0)

firefox_node=$("${hg_cmd[@]}" -R "$SRC_DIR" log -r "$FIREFOX_TAG" -T '{node}')
echo "    node: $firefox_node"

echo "==> applying Firefox-side ANGLE integration patches"
shopt -s nullglob
patch_files=("$ROOT_DIR"/patches/*.patch)
for patch_file in "${patch_files[@]}"; do
  echo "    $(basename -- "$patch_file")"
  patch --batch --forward --fuzz=0 -p"$PATCH_STRIP" -d "$SRC_DIR" < "$patch_file"
done

"$ROOT_DIR/scripts/vendor-angle.sh"

angle_revision=$(python3 - "$SRC_DIR/gfx/angle/moz.yaml" <<'PY'
import re
import sys
text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"^\s*revision:\s*([0-9a-f]{40})\s*$", text, re.MULTILINE)
print(match.group(1) if match else "unknown")
PY
)

mkdir -p "$ROOT_DIR/build"
{
  printf 'firefox_repo=%s\n' "$FIREFOX_REPO"
  printf 'firefox_tag=%s\n' "$FIREFOX_TAG"
  printf 'firefox_node=%s\n' "$firefox_node"
  printf 'angle_revision=%s\n' "$angle_revision"
  printf 'patches=%s\n' "${#patch_files[@]}"
  printf 'prepared_at_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$ROOT_DIR/build/source-info.txt"

echo "==> source prepared: $SRC_DIR"
