#!/usr/bin/env bash
# pull-updates.sh — fetch and merge upstream into machine branch (idempotent)
# Default: follow main (D1). Respects hosts/<host>/host.yaml.
# NEVER rebases pushed machine branches. NEVER stows by default (protect_live_config).
set -euo pipefail

cd "$(dirname "$0")/.."

HOSTNAME="$(hostname -s | tr '[:upper:]' '[:lower:]')"
MACHINE_BRANCH="machine/${HOSTNAME}"
HOST_FILE="hosts/${HOSTNAME}/host.yaml"

DO_STOW=false
DO_VALIDATE=true

usage() {
  cat <<'USAGE'
Usage: pull-updates.sh [--stow] [--no-validate] [--help]
  --stow         Also run stow after merge (OFF by default; protects live config)
  --no-validate  Skip validation after merge
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --stow) DO_STOW=true ;;
    --no-validate) DO_VALIDATE=false ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

read_follow() {
  local follow="main"
  if [[ -f "$HOST_FILE" ]]; then
    local v
    v=$(awk -F': *' '/^follow:/{gsub(/["'"'"' ]/,"",$2); print $2; exit}' "$HOST_FILE" 2>/dev/null || true)
    if [[ "$v" == "main" || "$v" == "staging" ]]; then
      follow="$v"
    fi
  fi
  echo "$follow"
}

FOLLOW="$(read_follow)"

echo "=== Pull updates ==="
echo "Host: ${HOSTNAME}"
echo "Machine branch: ${MACHINE_BRANCH}"
echo "Follow: ${FOLLOW}"
echo "Auto-stow: ${DO_STOW}"

# Guard: never run checkout/merge over a dirty tracked tree (would fail or risk live drift).
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "ERROR: tracked working tree has uncommitted changes; aborting pull (no force checkout)." >&2
  echo "  Review with './scripts/dotctl drift', then commit via './scripts/dotctl capture'" >&2
  echo "  (on ${MACHINE_BRANCH}, allow-list + secret scan) or resolve manually." >&2
  exit 1
fi
if [[ -d "$(git rev-parse --git-path rebase-merge)" || -d "$(git rev-parse --git-path rebase-apply)" ]]; then
  echo "ERROR: rebase in progress; finish or abort it before pulling (merge-only policy)." >&2
  exit 1
fi

echo "1. Fetching all remotes..."
git fetch --all --prune

echo "2. Ensuring follow branch '${FOLLOW}' is available locally..."
if git show-ref --verify --quiet "refs/remotes/origin/${FOLLOW}"; then
  if git show-ref --verify --quiet "refs/heads/${FOLLOW}"; then
    git checkout "${FOLLOW}"
    git merge --ff-only "origin/${FOLLOW}" 2>/dev/null || git merge --no-edit "origin/${FOLLOW}" || true
  else
    git checkout -b "${FOLLOW}" "origin/${FOLLOW}"
  fi
elif git show-ref --verify --quiet "refs/heads/${FOLLOW}"; then
  git checkout "${FOLLOW}"
else
  # bootstrap case: follow branch doesn't exist remotely yet; fall back to main
  echo "WARN: origin/${FOLLOW} not found; falling back to main"
  FOLLOW="main"
  if git show-ref --verify --quiet "refs/remotes/origin/main"; then
    git checkout -B main origin/main 2>/dev/null || git checkout main || true
  elif git show-ref --verify --quiet "refs/heads/main"; then
    git checkout main
  else
    echo "No main/staging found — staying on current branch"
  fi
fi

echo "3. Ensuring machine branch exists and merging '${FOLLOW}' into it (merge, never rebase)..."
if git show-ref --verify --quiet "refs/heads/${MACHINE_BRANCH}"; then
  git checkout "${MACHINE_BRANCH}"
  git merge --no-edit "${FOLLOW}" || {
    echo "WARN: merge had conflicts; resolve manually. No auto-stow/validate will run." >&2
    exit 1
  }
elif git show-ref --verify --quiet "refs/remotes/origin/${MACHINE_BRANCH}"; then
  git checkout -b "${MACHINE_BRANCH}" "origin/${MACHINE_BRANCH}"
  git merge --no-edit "${FOLLOW}" || {
    echo "WARN: merge had conflicts; resolve manually. No auto-stow/validate will run." >&2
    exit 1
  }
else
  git checkout -b "${MACHINE_BRANCH}" "${FOLLOW}"
  git push -u origin "${MACHINE_BRANCH}" || true
fi

echo "4. Re-stowing packages..."
if $DO_STOW; then
  ./scripts/stow.sh || true
else
  echo "  (skipped — auto_stow is off; protects live config. Use --stow to apply.)"
fi

echo "5. Running validation..."
if $DO_VALIDATE; then
  ./scripts/validate.sh || true
else
  echo "  (skipped)"
fi

echo "=== Pull complete ==="
exit 0
