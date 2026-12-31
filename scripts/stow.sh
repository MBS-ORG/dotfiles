#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

OS=""
YES=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --os) OS="$2"; shift 2 ;;
    --yes) YES=true; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: stow.sh [--yes] [--os <name>] [package...]
  --yes   Required. Applies stow symlinks into $HOME (explicit opt-in).
          Refuses to run without --yes to protect live config.
EOF
      exit 0
      ;;
    --*) echo "Error: unknown option '$1'" >&2; exit 1 ;;
    *)    break ;;
  esac
done
if [[ -n "$OS" ]]; then
  echo "  info: --os '$OS' accepted (OS-specific stow not yet implemented)" >&2
fi

# Explicit check that manifests is never present under packages/
if [[ -d "packages/manifests" ]]; then
  echo "Error: manifests/ must never be nested inside packages/" >&2
  exit 1
fi

if [[ "$YES" != "true" ]]; then
  echo "ERROR: stow.sh refuses to modify \$HOME without explicit --yes." >&2
  echo "  This protects live config. Re-run as: ./scripts/stow.sh --yes [packages...]" >&2
  echo "  Or use: ./scripts/dotctl apply --yes [packages...]" >&2
  exit 2
fi

stow_one() {
  local name="$1"
  echo "  stow: $name"
  # --no-folding avoids collapsing shared directories into symlinks that can
  # clobber live config outside the selected package.
  stow -R --no-folding --target="$HOME" --dir=packages "$name"
}

# Packages that only apply to specific desktops/tools; apply explicitly when needed.
HOST_SCOPED=" kde agent windows-terminal "

if [[ $# -eq 0 ]]; then
  HOSTNAME="${DOTFILES_HOST:-$(hostname -s | tr '[:upper:]' '[:lower:]')}"
  mapfile -t SELECTED < <(python3 scripts/host-config.py --host "$HOSTNAME" packages 2>/dev/null || true)
  if [[ ${#SELECTED[@]} -gt 0 ]]; then
    for name in "${SELECTED[@]}"; do stow_one "$name"; done
    echo "Selected packages stowed (from hosts/${HOSTNAME}/host.yaml)."
  else
    for pkg in packages/*/; do
      [[ -d "$pkg" ]] || continue
      name=$(basename "$pkg")
      [[ "$name" == "manifests" ]] && continue
      if [[ "$HOST_SCOPED" == *" $name "* ]]; then
        echo "  skip: $name (host-scoped; pass explicitly to apply)" >&2
        continue
      fi
      stow_one "$name"
    done
    echo "All default packages stowed."
  fi
else
  for name in "$@"; do
    if [[ ! -d "packages/$name" ]]; then
      echo "Error: package '$name' not found" >&2
      exit 1
    fi
    if [[ "$name" == "manifests" ]]; then
      echo "Error: manifests is not a stow package" >&2
      exit 1
    fi
    stow_one "$name"
  done
fi
