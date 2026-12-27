#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Automation scripts must not use blanket staging commands.
# Match actual command invocations (git add . / -A / --all / -u) not prose.
bad=$(grep -nE '^[[:space:]]*(git[[:space:]]+add[[:space:]]+(\.|-A|--all)([[:space:]]|$)|git[[:space:]]+add[[:space:]]+-u([[:space:]]|$))' scripts/push-changes.sh scripts/pull-updates.sh scripts/bootstrap.sh || true)
if [[ -n "$bad" ]]; then
  echo "FAIL: blanket git add found:"
  echo "$bad"
  exit 1
fi

echo "PASS: no blanket git add in automation scripts"
