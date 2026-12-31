#!/usr/bin/env bash
# pull-updates.sh — fetch and merge upstream follow branch into machine branch.
# Safe by default: NO stow, NO branch-hopping to follow branch, NO rebase.
# Merge target is origin/<follow> (not local follow). Conflicts abort cleanly.
set -euo pipefail

cd "$(dirname "$0")/.."

HOSTNAME="${DOTFILES_HOST:-$(hostname -s | tr '[:upper:]' '[:lower:]')}"
MACHINE_BRANCH="machine/${HOSTNAME}"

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

# Real YAML parsing; fails closed on malformed host.yaml (H3/C4.3).
FOLLOW="$(python3 scripts/host-config.py --host "$HOSTNAME" follow)"

echo "=== Pull updates ==="
echo "Host: ${HOSTNAME}"
echo "Machine branch: ${MACHINE_BRANCH}"
echo "Follow: ${FOLLOW}"
echo "Auto-stow: ${DO_STOW}"

# Lock: prevent overlap with capture/other pulls (C4e).
LOCK_DIR="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-sync-${HOSTNAME}.lock"
if command -v flock >/dev/null 2>&1; then
  mkdir -p "$LOCK_DIR"
  exec 9>"$LOCK_DIR/lock"
  if ! flock -n 9; then
    echo "ERROR: another dotfiles sync/capture is running (lock: $LOCK_DIR/lock)." >&2
    exit 1
  fi
fi

# Guard: never operate over a dirty tracked tree or in-progress git operation.
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "ERROR: tracked working tree has uncommitted changes; aborting pull (no force checkout)." >&2
  echo "  Review with './scripts/dotctl drift', then commit via './scripts/dotctl capture'" >&2
  echo "  (on ${MACHINE_BRANCH}, allow-list + secret scan) or resolve manually." >&2
  exit 1
fi
for p in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD; do
  if [[ -e "$(git rev-parse --git-path "$p")" ]]; then
    echo "ERROR: git operation in progress ($p). Finish or abort it before pulling." >&2
    exit 1
  fi
done

current_branch="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$current_branch" != "$MACHINE_BRANCH" ]]; then
  echo "ERROR: refusing to run on '$current_branch' (expected '$MACHINE_BRANCH')." >&2
  echo "  Switch to the machine branch first; this script never changes branches." >&2
  exit 1
fi

echo "1. Fetching all remotes..."
git fetch --all --prune

if ! git show-ref --verify --quiet "refs/remotes/origin/${FOLLOW}"; then
  echo "ERROR: origin/${FOLLOW} not found; refusing to guess." >&2
  exit 1
fi

echo "2. Merging origin/${FOLLOW} into ${MACHINE_BRANCH} (merge, never rebase)..."
if ! git merge --no-edit "origin/${FOLLOW}"; then
  echo "ERROR: merge conflict while merging origin/${FOLLOW} into ${MACHINE_BRANCH}." >&2
  echo "  Aborting merge to leave the repo clean (no auto-stow/validate ran)." >&2
  git merge --abort || true
  exit 1
fi

echo "3. Re-stowing packages..."
if $DO_STOW; then
  ./scripts/stow.sh --yes
else
  echo "  (skipped — auto_stow is off; protects live config. Use --stow to apply explicitly.)"
fi

echo "4. Running validation..."
if $DO_VALIDATE; then
  ./scripts/validate.sh
else
  echo "  (skipped)"
fi

echo "=== Pull complete ==="
