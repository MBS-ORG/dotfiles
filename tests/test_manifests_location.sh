#!/usr/bin/env bash
# Test: manifests/ must never be nested inside packages/
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -d "packages/manifests" ]]; then
  echo "FAIL: manifests/ found inside packages/"
  exit 1
fi

if [[ ! -d "manifests" ]]; then
  echo "FAIL: manifests/ missing at repo root"
  exit 1
fi

echo "PASS: manifests/ is at repo root, not inside packages/"
