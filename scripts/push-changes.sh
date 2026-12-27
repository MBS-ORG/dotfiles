#!/usr/bin/env bash
# push-changes.sh — policy-gated capture: allow-list + secret-scan, then push.
# Never blanket-stage. Stage only explicit allow-listed paths.
# (no "git add ." / no "git add -A" / no unscoped "git add -u")
set -euo pipefail

cd "$(dirname "$0")/.."
HOSTNAME="$(hostname -s | tr '[:upper:]' '[:lower:]')"
MACHINE_BRANCH="machine/${HOSTNAME}"
HOST_FILE="hosts/${HOSTNAME}/host.yaml"

read_cfg() {
  local key="$1" default="$2"
  local v="$default"
  if [[ -f "$HOST_FILE" ]]; then
    v=$(awk -F': *' -v k="$key" '$1 ~ "^[[:space:]]*"k"$" {gsub(/["'"'"' ]/,"",$2); print $2; exit}' "$HOST_FILE" 2>/dev/null || true)
    [[ -z "$v" ]] && v="$default"
  fi
  echo "$v"
}

PUSH_ON_CAPTURE="$(read_cfg push_on_capture true)"
REQUIRE_SECRET_SCAN="$(read_cfg require_secret_scan true)"
ALLOWLIST_ONLY="$(read_cfg allowlisted_paths_only true)"

# Ensure we're on the machine branch
current_branch="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$current_branch" != "$MACHINE_BRANCH" ]]; then
  echo "Not on machine branch ($current_branch != $MACHINE_BRANCH) — skipping capture"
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

if [[ "$REQUIRE_SECRET_SCAN" == "true" && ! -x "$SECRET_SCAN" ]]; then
  echo "ERROR: policy/secret-scan.sh missing or not executable" >&2
  exit 1
fi

# Get all changed files (unstaged + staged) — explicit list, never blanket add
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
    # support directory prefix patterns like packages/* -> packages/...
    if [[ "$pat" == */\* && "$f" == ${pat%/\*}/* ]]; then
      return 0
    fi
  done
  return 1
}

# Stage only allowed paths
for f in "${CHANGED[@]}"; do
  [[ -z "$f" ]] && continue
  if [[ "$ALLOWLIST_ONLY" == "true" ]]; then
    if is_allowed "$f"; then
      git add -- "$f"
    else
      echo "SKIPPING non-allowed path: $f" >&2
    fi
  else
    # Even when allowlist is off (not recommended), never add ignored secrets by default.
    git add -- "$f"
  fi
done

# If nothing staged, exit
if git diff --cached --quiet; then
  echo "No allowed changes to commit"
  exit 0
fi

# Run secret scan on staged diff
if [[ "$REQUIRE_SECRET_SCAN" == "true" ]]; then
  if ! "$SECRET_SCAN"; then
    echo "ERROR: Secret scan failed - aborting commit" >&2
    git reset HEAD >/dev/null 2>&1 || true
    exit 1
  fi
fi

TIMESTAMP="$(date '+%Y-%m-%d %H:%M')"
git commit -m "auto(${HOSTNAME}): sync ${TIMESTAMP}"

if [[ "$PUSH_ON_CAPTURE" == "true" ]]; then
  git push origin "${MACHINE_BRANCH}"
  echo "Pushed ${MACHINE_BRANCH} at ${TIMESTAMP}"
else
  echo "Committed locally (push_on_capture=false)."
fi
