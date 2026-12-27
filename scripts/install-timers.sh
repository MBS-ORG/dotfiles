#!/usr/bin/env bash
# Install/refresh dotfiles systemd user timers (opt-in). Does NOT enable by default.
# Unit templates use @REPO_ROOT@ so installed units point at the actual clone path.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO_ROOT="$(pwd)"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
mkdir -p "$UNIT_DIR"

# systemd accepts quotes around paths containing whitespace.
REPO_FOR_UNIT="$REPO_ROOT"
if [[ "$REPO_FOR_UNIT" =~ [[:space:]] ]]; then
  REPO_FOR_UNIT="\"${REPO_FOR_UNIT}\""
fi

for f in dotfiles-pull.service dotfiles-pull.timer dotfiles-capture.service dotfiles-capture.timer; do
  sed -e "s|@REPO_ROOT@|${REPO_FOR_UNIT}|g" "scripts/systemd-user/$f" > "$UNIT_DIR/$f"
  chmod 0644 "$UNIT_DIR/$f"
  echo "installed $UNIT_DIR/$f"
done

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload
  echo "systemd user daemon reloaded"
  echo "Timers are NOT enabled by default. Use: dotctl timers apply  (or start/stop)"
else
  echo "systemctl not found; units installed but not loaded"
fi
