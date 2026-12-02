#!/usr/bin/env bash
# push-changes.sh — auto-commit and push machine-specific changes (safe by policy)
set -euo pipefail

cd "$(dirname "$0")/.."
HOSTNAME="$(hostname -s | tr '[:upper:]' '[:lower:]')"
MACHINE_BRANCH="machine/${HOSTNAME}"

# Ensure we're on the machine branch
current_branch="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$current_branch" != "$MACHINE_BRANCH" ]]; then
  echo "Not on machine branch ($current_branch != $MACHINE_BRANCH) — skipping auto-push"
  exit 0
fi

# Nothing to commit?
if git diff --quiet && git diff --cached --quiet; then
  echo "Nothing to commit"
  exit 0
fi

ALLOWED_FILE="$(pwd)/policy/allowed-paths.txt"
SECRET_SCAN="$(pwd)/policy/secret-scan.sh"

if [[ ! -f "$ALLOWED_FILE" ]]; then
  echo "ERROR: policy/allowed-paths.txt missing" >&2
  exit 1
fi

if [[ ! -x "$SECRET_SCAN" ]]; then
  echo "ERROR: policy/secret-scan.sh missing or not executable" >&2
  exit 1
fi

# Get all changed files (unstaged + staged)
mapfile -t CHANGED < <( { git diff --name-only; git diff --cached --name-only; } | sort -u )

if [[ ${#CHANGED[@]} -eq 0 ]]; then
  echo "Nothing to commit"
  exit 0
fi

# Build allow patterns (skip comments/empty)
ALLOW_PATTERNS=()
while IFS= read -r line; do
  [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
  ALLOW_PATTERNS+=("$line")
done < "$ALLOWED_FILE"

is_allowed() {
  local f="$1"
  for pat in "${ALLOW_PATTERNS[@]}"; do
    # shellcheck disable=SC2053  # intentional glob match against allow-list patterns
    if [[ "$f" == $pat ]]; then
      return 0
    fi
  done
  return 1
}

# Stage only allowed paths (never git add ., never bare git add -u across whole tree)
for f in "${CHANGED[@]}"; do
  [[ -z "$f" ]] && continue
  if is_allowed "$f"; then
    git add -- "$f"
  else
    echo "SKIPPING non-allowed path: $f" >&2
  fi
done

# If nothing staged, exit
if git diff --cached --quiet; then
  echo "No allowed changes to commit"
  exit 0
fi

# Run secret scan on staged diff
if ! "$SECRET_SCAN"; then
  echo "ERROR: Secret scan failed - aborting commit" >&2
  git reset HEAD >/dev/null 2>&1 || true
  exit 1
fi

TIMESTAMP="$(date '+%Y-%m-%d %H:%M')"
git commit -m "auto: ${TIMESTAMP} — ${HOSTNAME} sync"
git push origin "${MACHINE_BRANCH}"
echo "Pushed ${MACHINE_BRANCH} at ${TIMESTAMP}"
