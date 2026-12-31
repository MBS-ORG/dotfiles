#!/usr/bin/env bash
# push-changes.sh — policy-gated capture with isolated temporary index.
# Policy comes only from committed HEAD; the real index is never touched.
set -euo pipefail

cd "$(dirname "$0")/.."
HOSTNAME="${DOTFILES_HOST:-$(hostname -s | tr '[:upper:]' '[:lower:]')}"
MACHINE_BRANCH="machine/${HOSTNAME}"

# Lock: prevent overlap with pull (C4e).
LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-sync-${HOSTNAME}.lock"
if command -v flock >/dev/null 2>&1; then
  mkdir -p "$LOCK_DIR"
  exec 9>"$LOCK_DIR/lock"
  if ! flock -n 9; then
    echo "ERROR: another dotfiles sync/capture is running (lock: $LOCK_DIR/lock)." >&2
    exit 1
  fi
fi

POLICY_HELPER="$(pwd)/scripts/capture-policy.py"
SECRET_SCAN="$(pwd)/policy/secret-scan.sh"
VALIDATE="$(pwd)/scripts/validate.sh"

if [[ ! -x "$POLICY_HELPER" || ! -x "$SECRET_SCAN" ]]; then
  echo "ERROR: capture policy helper or secret scanner missing" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
TINDEX="$tmp/index"

# Compute allowed paths + policy flags from committed HEAD only.
policy_rc=0
python3 "$POLICY_HELPER" "$HOSTNAME" >"$tmp/allowed" 2>"$tmp/policy.out" || policy_rc=$?
cat "$tmp/policy.out" >&2
if [[ $policy_rc -eq 2 ]]; then
  exit 0
elif [[ $policy_rc -ne 0 ]]; then
  echo "ERROR: capture policy failed" >&2
  exit 1
fi
mapfile -d '' -t ALLOWED < "$tmp/allowed"
PUSH_ON_CAPTURE="$(sed -n 's/^PUSH_ON_CAPTURE=//p' "$tmp/policy.out" | tail -1)"
PUSH_ON_CAPTURE="${PUSH_ON_CAPTURE:-true}"

if [[ ${#ALLOWED[@]} -eq 0 ]]; then
  echo "Nothing to commit"
  exit 0
fi

# Isolated index seeded from HEAD — never touches the user's real index.
GIT_INDEX_FILE="$TINDEX" git read-tree HEAD
GIT_INDEX_FILE="$TINDEX" git add -A -- "${ALLOWED[@]}"

if GIT_INDEX_FILE="$TINDEX" git diff --cached --quiet HEAD; then
  echo "No allowed changes to commit"
  exit 0
fi

# Secret scan over added lines in the temporary index (always on, fail-closed).
if ! GIT_INDEX_FILE="$TINDEX" "$SECRET_SCAN"; then
  echo "ERROR: Secret scan failed - aborting commit (your index is untouched)" >&2
  exit 1
fi

# Honest validation before committing.
if ! "$VALIDATE" --quick; then
  echo "ERROR: validation failed - aborting capture" >&2
  exit 1
fi

TIMESTAMP="$(date '+%Y-%m-%d %H:%M')"
TREE="$(GIT_INDEX_FILE="$TINDEX" git write-tree)"
PARENT="$(git rev-parse HEAD)"
NEW="$(git commit-tree "$TREE" -p "$PARENT" -m "auto(${HOSTNAME}): sync ${TIMESTAMP}")"
# Compare-and-swap prevents racing with a concurrent branch move.
git update-ref -m "capture: ${TIMESTAMP}" "refs/heads/${MACHINE_BRANCH}" "$NEW" "$PARENT"

if [[ "$PUSH_ON_CAPTURE" == "true" ]]; then
  git push origin "${MACHINE_BRANCH}"
  echo "Pushed ${MACHINE_BRANCH} at ${TIMESTAMP}"
else
  echo "Committed locally (push_on_capture=false)."
fi
