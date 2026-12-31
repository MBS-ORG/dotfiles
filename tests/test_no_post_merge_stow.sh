#!/usr/bin/env bash
# Regression: post-merge hook must NOT stow into $HOME.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=t@example.invalid

git init -q "$TMP/repo"
git -C "$TMP/repo" config user.name Test
git -C "$TMP/repo" config user.email t@example.invalid
mkdir -p "$TMP/repo/scripts" "$TMP/repo/packages/demo" "$TMP/repo/.githooks"
cp "$ROOT/scripts/stow.sh" "$TMP/repo/scripts/stow.sh"
cp "$ROOT/.githooks/post-merge" "$TMP/repo/.githooks/post-merge"
chmod +x "$TMP/repo/scripts/stow.sh" "$TMP/repo/.githooks/post-merge"
printf '# demo\n' > "$TMP/repo/packages/demo/.demorc"
git -C "$TMP/repo" add -A && git -C "$TMP/repo" commit -qm "seed"
git -C "$TMP/repo" config core.hooksPath .githooks

git -C "$TMP/repo" checkout -qb feat
echo "x" > "$TMP/repo/packages/demo/x.txt"
git -C "$TMP/repo" add -A && git -C "$TMP/repo" commit -qm "feat"
git -C "$TMP/repo" checkout -q master 2>/dev/null || git -C "$TMP/repo" checkout -q main 2>/dev/null || git -C "$TMP/repo" checkout -q "$(git -C "$TMP/repo" branch --show-current)"

FAKE_HOME="$TMP/home"; mkdir -p "$FAKE_HOME"
(cd "$TMP/repo" && HOME="$FAKE_HOME" git merge --no-edit feat >"$TMP/merge.out" 2>&1) || { cat "$TMP/merge.out"; fail "merge failed"; }

links=$(find "$FAKE_HOME" -type l 2>/dev/null | wc -l | tr -d ' ')
[[ "$links" == "0" ]] || fail "post-merge created symlinks in HOME (count=$links)"
if grep -q "re-stowing packages" "$TMP/merge.out"; then fail "post-merge attempted stow"; fi

echo "PASS: post-merge hook did not stow"
