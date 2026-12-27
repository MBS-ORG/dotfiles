#!/usr/bin/env bash
# Install/refresh dotfiles systemd user timers (opt-in). Does NOT enable by default.
set -euo pipefail
cd "$(dirname "$0")/.."

UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
mkdir -p "$UNIT_DIR"

for f in dotfiles-pull.service dotfiles-pull.timer dotfiles-capture.service dotfiles-capture.timer; do
  install -m 0644 "scripts/systemd-user/$f" "$UNIT_DIR/$f"
  echo "installed $UNIT_DIR/$f"
done

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload
  echo "systemd user daemon reloaded"
  echo "Timers are NOT enabled by default. Use: dotctl timers apply  (or start/stop)"
else
  echo "systemctl not found; units installed but not loaded"
fi
