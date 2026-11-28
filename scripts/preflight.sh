#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

mode=${1:-}
if [[ -n "$mode" && "$mode" != "--for-build" ]]; then
  echo "usage: $0 [--for-build]" >&2
  exit 64
fi

required_files=(
  README.md
  mozconfig
  docs/firefox-161-angle-vulkan-design.md
  docs/implementation-status.md
  patches/README.md
  .github/workflows/firefox-angle-arm64.yml
  scripts/prepare.sh
  scripts/vendor-angle.sh
  scripts/install-gn.sh
  scripts/build.sh
  scripts/package.sh
  scripts/verify-angle.sh
  patches/0001-angle-linux-vulkan-build.patch
  patches/0002-gecko-isolated-angle-loader.patch
  patches/0003-webgl-angle-provider.patch
)

echo "==> checking required files"
for path in "${required_files[@]}"; do
  if [[ ! -s "$path" ]]; then
    echo "ERROR: missing or empty file: $path" >&2
    exit 1
  fi
done

echo "==> checking script syntax and executable bits"
for script in scripts/*.sh; do
  if [[ ! -x "$script" ]]; then
    echo "ERROR: script is not executable: $script" >&2
    exit 1
  fi
  bash -n "$script"
done

echo "==> checking mozconfig contract"
for option in \
  'ac_add_options --enable-application=browser' \
  'ac_add_options --enable-optimize' \
  'ac_add_options --enable-linker=lld' \
  'mk_add_options MOZ_OBJDIR=@TOPSRCDIR@/obj-arm64'; do
  if ! grep -Fqx "$option" mozconfig; then
    echo "ERROR: mozconfig is missing: $option" >&2
    exit 1
  fi
done

echo "==> checking workflow contract"
workflow=.github/workflows/firefox-angle-arm64.yml
for needle in \
  'workflow_dispatch:' \
  'run_build:' \
  'ubuntu-24.04-arm' \
  'scripts/preflight.sh --for-build'; do
  if ! grep -Fq "$needle" "$workflow"; then
    echo "ERROR: workflow is missing: $needle" >&2
    exit 1
  fi
done

if [[ "$mode" == "--for-build" ]]; then
  echo "==> checking ANGLE patch set"
  shopt -s nullglob
  mapfile -d '' patches < <(find patches -maxdepth 1 -type f -name '*.patch' -print0 | sort -z)
  if (( ${#patches[@]} == 0 )); then
    echo "ERROR: no patches/*.patch found." >&2
    echo "Refusing a target build: a stock Firefox build is not an ANGLE port." >&2
    echo "See patches/README.md for the required patch set." >&2
    exit 1
  fi
  echo "    found ${#patches[@]} patch file(s):"
  for patch_file in "${patches[@]}"; do
    if [[ ! -s "$patch_file" ]]; then
      echo "ERROR: empty patch file: $patch_file" >&2
      exit 1
    fi
    printf '      %s\n' "${patch_file#"$ROOT_DIR"/}"
  done
  if ! grep -Fq '"linux": "//:libEGL"' \
      patches/0001-angle-linux-vulkan-build.patch; then
    echo "ERROR: Linux ANGLE target is missing from patch 0001" >&2
    exit 1
  fi
  if ! grep -Fq 'LOCAL_EGL_PLATFORM_ANGLE_TYPE_VULKAN_ANGLE' \
      patches/0002-gecko-isolated-angle-loader.patch; then
    echo "ERROR: ANGLE Vulkan display code is missing from patch 0002" >&2
    exit 1
  fi

  echo "==> checking build tools"
  for tool in hg patch python3 tar xz file gn; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "ERROR: required build tool is not installed: $tool" >&2
      exit 1
    fi
  done
fi

printf 'OK: repository preflight passed%s\n' "${mode:+ ($mode)}"
