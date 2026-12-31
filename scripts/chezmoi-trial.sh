#!/usr/bin/env bash
# chezmoi-trial.sh — hermetic chezmoi trial in a temporary HOME.
# Targets: git, starship, zsh. Never touches real $HOME or the real repo.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHEZMOI="${CHEZMOI_BIN:-$(command -v chezmoi 2>/dev/null || true)}"
if [[ -z "$CHEZMOI" ]]; then
  echo "SKIP: chezmoi not installed (set CHEZMOI_BIN=/path/to/chezmoi)"
  exit 0
fi

TMP="$(mktemp -d)"
if [[ "${KEEP_TRIAL:-0}" == "1" ]]; then
  echo "Trial dir: $TMP (KEEP_TRIAL=1; remove manually when done)"
else
  trap 'rm -rf "$TMP"' EXIT
fi
HOME_DIR="$TMP/home"
SRC_DIR="$TMP/source"
mkdir -m 700 "$HOME_DIR" "$SRC_DIR"
mkdir -p "$HOME_DIR/.config"

copy_seed() {
  mkdir -p "$(dirname "$HOME_DIR/$2")"
  cp "$ROOT/$1" "$HOME_DIR/$2"
}
copy_seed packages/git/.gitconfig          .gitconfig
copy_seed packages/starship/.config/starship.toml .config/starship.toml
copy_seed packages/zsh/.config/zsh/.zshrc  .zshrc

export HOME="$HOME_DIR"
export XDG_CONFIG_HOME="$HOME_DIR/.config"
export XDG_DATA_HOME="$HOME_DIR/.local/share"
export XDG_CACHE_HOME="$HOME_DIR/.cache"

cd "$HOME_DIR"
"$CHEZMOI" init --source "$SRC_DIR"
"$CHEZMOI" add .gitconfig .config/starship.toml .zshrc

echo "=== chezmoi managed ==="
"$CHEZMOI" managed
echo "=== chezmoi diff (clean) ==="
"$CHEZMOI" diff
echo "=== chezmoi apply --dry-run (clean) ==="
"$CHEZMOI" apply --dry-run

# Simulate drift and restore
printf '\n# trial drift\n' >> "$HOME_DIR/.config/starship.toml"
echo "=== chezmoi diff (after drift) ==="
"$CHEZMOI" diff
"$CHEZMOI" apply --force
echo "=== chezmoi diff (after re-apply; empty = clean) ==="
"$CHEZMOI" diff

if [[ -n "$("$CHEZMOI" diff)" ]]; then
  echo "FAIL: chezmoi apply did not restore drifted file" >&2
  exit 1
fi
echo "PASS: chezmoi trial (git, starship, zsh) clean; no effect on real HOME"
if [[ "${KEEP_TRIAL:-0}" == "1" ]]; then
  echo "Rollback: rm -rf '$TMP'"
fi
