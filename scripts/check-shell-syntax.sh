#!/usr/bin/env bash
# Check syntax (and optionally ShellCheck) for every shell script in the repo,
# including extensionless scripts such as scripts/dotctl and install.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

mapfile -t files < <(
  {
    find scripts policy tests .githooks -type f 2>/dev/null
    [[ -f install.sh ]] && echo "install.sh"
  } | sort -u | while IFS= read -r f; do
    if head -1 "$f" 2>/dev/null | grep -qE '^#!.*(bash|sh)( |$)'; then
      printf '%s\n' "$f"
    fi
  done
)

{
  find packages/bash -type f \( -name '.bashrc' -o -name '.profile' \) 2>/dev/null
  printf '%s\n' "${files[@]}"
} | while IFS= read -r f; do
  bash -n "$f"
done

if command -v shellcheck &>/dev/null; then
  shellcheck "${files[@]}"
fi
echo "OK: ${#files[@]} shell script(s) checked"
