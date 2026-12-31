#!/usr/bin/env bash
# Verify validate.sh reports config parse failures and still prints a summary,
# instead of silently aborting mid-run under set -e.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp -a "$root/." "$tmp/repo/"
cd "$tmp/repo"

# Duplicate [character] table (real-world broken starship.toml from minilap)
printf '\n[character]\nformat = "dup"\n' >> packages/starship/.config/starship.toml
# Broken YAML
printf ' Broken: [unclosed\n' >> hosts/minilap/host.yaml

set +e
out="$(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=.githooks ./scripts/validate.sh 2>&1)"
rc=$?
set -e

echo "$out" > "$tmp/validate.out"
for expected in "[FAIL] Invalid TOML:" "[FAIL] Invalid YAML:" "Status:   FAIL"; do
  if ! grep -Fq "$expected" "$tmp/validate.out"; then
    echo "FAIL: missing '$expected' in validate output" >&2
    tail -20 "$tmp/validate.out" >&2
    exit 1
  fi
done
if [[ $rc -eq 0 ]]; then
  echo "FAIL: validate.sh returned 0 on invalid configs" >&2
  exit 1
fi
if grep -q 'trace: built-in: git fetch' "$tmp/validate.out"; then
  echo "FAIL: validate.sh fetched from a remote" >&2
  exit 1
fi
echo "PASS: validate.sh reports TOML/YAML errors, prints summary, exits nonzero, no fetch"
