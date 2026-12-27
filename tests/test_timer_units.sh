#!/usr/bin/env bash
# test_timer_units.sh — ensure systemd units target the real clone path, not a hardcoded legacy path.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO_ROOT="$(pwd)"
UNIT_SRC="scripts/systemd-user"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

fail() { echo "FAIL: $*" >&2; exit 1; }

UNITS=(dotfiles-pull.service dotfiles-pull.timer dotfiles-capture.service dotfiles-capture.timer)
for u in "${UNITS[@]}"; do
  [[ -f "$UNIT_SRC/$u" ]] || fail "missing template $UNIT_SRC/$u"
  if grep -q '%h/\.config/dotfiles' "$UNIT_SRC/$u"; then
    fail "$UNIT_SRC/$u hardcodes %h/.config/dotfiles (use @REPO_ROOT@)"
  fi
done

grep -q '@REPO_ROOT@' scripts/install-timers.sh || fail 'install-timers.sh does not substitute @REPO_ROOT@'

for u in dotfiles-pull.service dotfiles-capture.service; do
  rendered="$(sed -e "s|@REPO_ROOT@|${REPO_ROOT}|g" "$UNIT_SRC/$u")"
  wd="$(awk -F'= *' '/^WorkingDirectory=/{print $2; exit}' <<< "$rendered")"
  exec_start="$(awk -F'= *' '/^ExecStart=/{print $2; exit}' <<< "$rendered")"
  [[ "$wd" == "$REPO_ROOT" ]] || fail "$u WorkingDirectory ($wd) != $REPO_ROOT"
  [[ "$exec_start" == "$REPO_ROOT"/* ]] || fail "$u ExecStart ($exec_start) does not target repo"
  script_rel="${exec_start#"$REPO_ROOT"/}"
  [[ -f "$REPO_ROOT/$script_rel" ]] || fail "$u ExecStart script missing: $script_rel"
done

# If units are already installed, verify they point at real paths too.
for u in dotfiles-pull.service dotfiles-capture.service; do
  if [[ -f "$UNIT_DIR/$u" ]]; then
    wd="$(awk -F'= *' '/^WorkingDirectory=/{print $2; exit}' "$UNIT_DIR/$u")"
    wd="${wd%\"}"
    wd="${wd#\"}"
    exec_start="$(awk -F'= *' '/^ExecStart=/{print $2; exit}' "$UNIT_DIR/$u")"
    exec_start="${exec_start%\"}"
    exec_start="${exec_start#\"}"
    [[ -d "$wd" ]] || fail "installed $u WorkingDirectory does not exist: $wd"
    [[ -f "${exec_start#* }" || -f "$exec_start" ]] || fail "installed $u ExecStart script does not exist: $exec_start"
  fi
done

echo "PASS: timer units target real repo path"
