#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p manifests

echo "Generating manifests..."

# pacman (Arch / CachyOS / Manjaro / EndeavourOS)
if command -v pacman &>/dev/null; then
  pacman -Qqen 2>/dev/null | sort > manifests/pacman.txt
  echo "  pacman (explicit native): $(wc -l < manifests/pacman.txt) packages"
  pacman -Qqem 2>/dev/null | sort > manifests/aur.txt
  echo "  aur/foreign (explicit):   $(wc -l < manifests/aur.txt) packages"
fi

# dpkg (Debian/Ubuntu)
if command -v dpkg &>/dev/null; then
  dpkg --get-selections | awk '{print $1}' | sort > manifests/dpkg.txt
  echo "  dpkg: $(wc -l < manifests/dpkg.txt) packages"
fi

# brew (macOS / Linuxbrew)
if command -v brew &>/dev/null; then
  brew leaves 2>/dev/null | sort > manifests/brew.txt
  echo "  brew (leaves): $(wc -l < manifests/brew.txt) packages"
fi

# flatpak
if command -v flatpak &>/dev/null; then
  flatpak list --app --columns=application 2>/dev/null | sort > manifests/flatpak.txt
  echo "  flatpak: $(wc -l < manifests/flatpak.txt) apps"
fi

# cargo
if command -v cargo &>/dev/null; then
  cargo install --list 2>/dev/null | grep -v '^path:' | grep -v '^[[:space:]]*$' | awk '{print $1}' | sort -u > manifests/cargo.txt
  echo "  cargo: $(wc -l < manifests/cargo.txt) crates"
fi

# npm global
if command -v npm &>/dev/null; then
  npm ls -g --depth=0 2>/dev/null | tail -n +2 | sed 's/.* //' | sort > manifests/npm.txt
  echo "  npm: $(wc -l < manifests/npm.txt) packages"
fi

echo "Done. Manifests in manifests/"
