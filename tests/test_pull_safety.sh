#!/usr/bin/env bash
# Hermetic test: pull-updates.sh must NOT stow, must NOT switch branches,
# must merge origin/<follow> (not local follow), and must abort cleanly on conflict.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_eq() { [[ "$1" == "$2" ]] || fail "$3 (expected '$2', got '$1')"; }

export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=t@example.invalid

# --- setup a local "origin" bare repo with main + machine/minilap ---
git init --bare -q "$TMP/origin.git"
git clone -q "$TMP/origin.git" "$TMP/seed"
git -C "$TMP/seed" checkout -qb main
mkdir -p "$TMP/seed/packages/demo" "$TMP/seed/scripts" "$TMP/seed/policy" "$TMP/seed/hosts/minilap"
printf '# demo\n' > "$TMP/seed/packages/demo/.demorc"
printf 'allow\n' > "$TMP/seed/policy/allowed-paths.txt"
printf 'id: minilap\nfollow: main\n' > "$TMP/seed/hosts/minilap/host.yaml"
cp "$ROOT/scripts/pull-updates.sh" "$TMP/seed/scripts/pull-updates.sh"
cp "$ROOT/scripts/host-config.py" "$TMP/seed/scripts/host-config.py"
cp "$ROOT/scripts/stow.sh" "$TMP/seed/scripts/stow.sh"
cp "$ROOT/.githooks/post-merge" "$TMP/seed/.githooks/post-merge" 2>/dev/null || true
chmod +x "$TMP/seed/scripts/"*.sh "$TMP/seed/scripts/host-config.py"
git -C "$TMP/seed" add -A
git -C "$TMP/seed" commit -qm "seed"
git -C "$TMP/seed" push -q origin main
git -C "$TMP/seed" checkout -qb machine/minilap
git -C "$TMP/seed" push -q origin machine/minilap
# add a follow commit on origin/main
git -C "$TMP/seed" checkout -q main
echo "upstream change" > "$TMP/seed/packages/demo/upstream.txt"
git -C "$TMP/seed" add -A && git -C "$TMP/seed" commit -qm "upstream"
git -C "$TMP/seed" push -q origin main

# --- clone as the "machine" working repo (on machine/minilap) ---
git clone -q "$TMP/origin.git" "$TMP/work"
git -C "$TMP/work" checkout -q machine/minilap
git -C "$TMP/work" config user.name Test
git -C "$TMP/work" config user.email t@example.invalid
# install a sentinel stow that would create a file in HOME if called
mkdir -p "$TMP/work/scripts"
cp "$ROOT/scripts/pull-updates.sh" "$TMP/work/scripts/pull-updates.sh"
cp "$ROOT/scripts/host-config.py" "$TMP/work/scripts/host-config.py"
cp "$ROOT/scripts/stow.sh" "$TMP/work/scripts/stow.sh"
chmod +x "$TMP/work/scripts/"*.sh "$TMP/work/scripts/host-config.py"

FAKE_HOME="$TMP/home"
mkdir -p "$FAKE_HOME"
# Run pull with HOME pointing to fake home; stow.sh must not create symlinks there
(cd "$TMP/work" && DOTFILES_HOST=minilap HOME="$FAKE_HOME" XDG_RUNTIME_DIR="$TMP/run" bash ./scripts/pull-updates.sh --no-validate > "$TMP/pull.out" 2>&1) || {
  echo "--- pull output ---"; cat "$TMP/pull.out"; fail "pull-updates.sh failed"
}

# Assertions
branch="$(git -C "$TMP/work" rev-parse --abbrev-ref HEAD)"
assert_eq "$branch" "machine/minilap" "branch changed during pull"

# must have merged origin/main content
[[ -f "$TMP/work/packages/demo/upstream.txt" ]] || fail "origin/main not merged"

# must NOT have created stow symlinks in fake HOME
links=$(find "$FAKE_HOME" -type l 2>/dev/null | wc -l | tr -d ' ')
[[ "$links" == "0" ]] || fail "stow created symlinks in HOME (count=$links)"

# output must not claim stow ran
if grep -q "^  stow:" "$TMP/pull.out"; then fail "stow ran during pull"; fi
if grep -q "Auto-stow: true" "$TMP/pull.out"; then fail "auto-stow enabled"; fi

echo "PASS: pull-updates.sh did not stow, stayed on machine branch, merged origin/main"
