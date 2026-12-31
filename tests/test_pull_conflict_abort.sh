#!/usr/bin/env bash
# Hermetic test: on merge conflict, pull-updates.sh must abort merge and leave clean state.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3 (expected '$2', got '$1')"; }
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=t@example.invalid

git init --bare -q "$TMP/origin.git"
git clone -q "$TMP/origin.git" "$TMP/seed"
git -C "$TMP/seed" checkout -qb main
mkdir -p "$TMP/seed/packages/demo" "$TMP/seed/hosts/minilap" "$TMP/seed/scripts"
printf 'id: minilap\nfollow: main\n' > "$TMP/seed/hosts/minilap/host.yaml"
echo "base" > "$TMP/seed/packages/demo/conflict.txt"
cp "$ROOT/scripts/pull-updates.sh" "$ROOT/scripts/stow.sh" "$TMP/seed/scripts/"; chmod +x "$TMP/seed/scripts/"*.sh
git -C "$TMP/seed" add -A && git -C "$TMP/seed" commit -qm "seed" && git -C "$TMP/seed" push -q origin main
git -C "$TMP/seed" checkout -qb machine/minilap && git -C "$TMP/seed" push -q origin machine/minilap
# diverging change on main
git -C "$TMP/seed" checkout -q main
echo "main version" > "$TMP/seed/packages/demo/conflict.txt"
git -C "$TMP/seed" commit -qam "main change" && git -C "$TMP/seed" push -q origin main

git clone -q "$TMP/origin.git" "$TMP/work"
git -C "$TMP/work" checkout -q machine/minilap
git -C "$TMP/work" config user.name Test
git -C "$TMP/work" config user.email t@example.invalid
cp "$ROOT/scripts/pull-updates.sh" "$ROOT/scripts/stow.sh" "$TMP/work/scripts/"; chmod +x "$TMP/work/scripts/"*.sh
# conflicting local change on machine branch
echo "machine version" > "$TMP/work/packages/demo/conflict.txt"
git -C "$TMP/work" commit -qam "machine change"

set +e
(cd "$TMP/work" && HOME="$TMP/home" XDG_RUNTIME_DIR="$TMP/run" bash ./scripts/pull-updates.sh --no-validate > "$TMP/pull.out" 2>&1)
rc=$?
set -e
[[ $rc -ne 0 ]] || fail "pull-updates.sh should fail on conflict"
branch="$(git -C "$TMP/work" rev-parse --abbrev-ref HEAD)"
assert_eq "$branch" "machine/minilap" "branch changed after conflict"
# must not be mid-merge
[[ ! -e "$TMP/work/.git/MERGE_HEAD" ]] || fail "left in MERGE_HEAD state"
# working tree must be clean of conflict markers state (merge aborted)
if git -C "$TMP/work" status --porcelain | grep -q '^UU'; then fail "unmerged files remain"; fi

echo "PASS: pull-updates.sh aborted cleanly on conflict"
