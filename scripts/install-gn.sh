#!/usr/bin/env bash
set -euo pipefail

# Ubuntu 24.04 ships GN 1000, which is too old for the Chromium build files
# used by the ANGLE revision vendored in Firefox 161. Install a pinned newer
# GN binary into an isolated tool directory and prepend it to GITHUB_PATH.
GN_VERSION="0.0~git20261103.2e3ba823-1"
GN_SHA256="6a95d70f299429908566a8d033534248e1a59f976b8ef71e6dc93049fa470ab3"
GN_URL="https://deb.debian.org/debian/pool/main/g/generate-ninja/generate-ninja_${GN_VERSION}_arm64.deb"

work_dir=${RUNNER_TEMP:-/tmp}/firefox-angle-gn
rm -rf "$work_dir"
mkdir -p "$work_dir"

deb="$work_dir/gn.deb"
echo "==> downloading GN $GN_VERSION"
curl --retry 4 --retry-delay 2 --retry-all-errors -fsSL "$GN_URL" -o "$deb"
echo "$GN_SHA256  $deb" | sha256sum -c -

echo "==> extracting GN"
dpkg-deb -x "$deb" "$work_dir/root"
gn_bin="$work_dir/root/usr/bin/gn"
if [[ ! -x "$gn_bin" ]]; then
  echo "ERROR: GN binary was not extracted to $gn_bin" >&2
  exit 1
fi

"$gn_bin" --version
gn_dir=$(dirname -- "$gn_bin")
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "$gn_dir" >> "$GITHUB_PATH"
else
  echo "GN installed at $gn_bin"
  echo "Add $gn_dir to PATH for subsequent commands."
fi
