#!/usr/bin/env bash
# pull-updates.sh — pull latest updates from staging, merge into machine branch, re-stow, validate
set -euo pipefail

cd "$(dirname "$0")/.."

HOSTNAME="$(hostname -s | tr '[:upper:]' '[:lower:]')"
MACHINE_BRANCH="machine/${HOSTNAME}"

echo "=== Pull updates ==="

echo "1. Fetching all remotes..."
git fetch --all

echo "2. Ensuring staging exists locally (checkout-or-create from main if missing)..."
if git show-ref --quiet "refs/heads/staging"; then
  git checkout staging
  if git show-ref --verify "refs/remotes/origin/staging" &>/dev/null; then
    git merge --ff-only origin/staging || git merge origin/staging || true
  fi
elif git show-ref --verify "refs/remotes/origin/staging" &>/dev/null; then
  git checkout -b staging origin/staging
elif git show-ref --quiet "refs/heads/main"; then
  git checkout -b staging main
  git push -u origin staging || true
else
  echo "No main/staging found — staying on current branch"
fi

echo "3. Ensuring machine branch exists and merging staging into it (merge, not rebase)..."
if git show-ref --quiet "refs/heads/${MACHINE_BRANCH}"; then
  git checkout "${MACHINE_BRANCH}"
  git merge staging --no-edit || true
elif git show-ref --verify "refs/remotes/origin/${MACHINE_BRANCH}" &>/dev/null; then
  git checkout -b "${MACHINE_BRANCH}" "origin/${MACHINE_BRANCH}"
  git merge staging --no-edit || true
elif git show-ref --quiet "refs/heads/staging"; then
  git checkout -b "${MACHINE_BRANCH}" staging
  git push -u origin "${MACHINE_BRANCH}" || true
else
  echo "Cannot determine base for machine branch — staying on current branch"
fi

echo "4. Re-stowing all packages..."
./scripts/stow.sh || true

echo "5. Running validation..."
./scripts/validate.sh || true

echo "=== Pull complete ==="
exit 0
