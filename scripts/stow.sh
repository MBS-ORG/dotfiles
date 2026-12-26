#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

OS=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --os) OS="$2"; shift 2 ;;
    *)    break ;;
  esac
done
if [[ -n "$OS" ]]; then
  echo "  info: --os '$OS' accepted (OS-specific stow not yet implemented)" >&2
fi

# Explicit check that manifests is never present under packages/
if [[ -d "packages/manifests" ]]; then
  echo "Error: manifests/ must never be nested inside packages/" >&2
  exit 1
fi

if [[ $# -eq 0 ]]; then
  for pkg in packages/*/; do
    [[ -d "$pkg" ]] || continue
    name=$(basename "$pkg")
    [[ "$name" == "manifests" ]] && continue
    echo "  stow: $name"
    stow -R --target="$HOME" --dir=packages "$name"
  done
  echo "All packages stowed."
else
  for name in "$@"; do
    if [[ ! -d "packages/$name" ]]; then
      echo "Error: package '$name' not found" >&2
      exit 1
    fi
    if [[ "$name" == "manifests" ]]; then
      echo "Error: manifests is not a stow package" >&2
      exit 1
    fi
    echo "  stow: $name"
    stow -R --target="$HOME" --dir=packages "$name"
  done
fi
