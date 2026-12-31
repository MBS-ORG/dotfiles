#!/usr/bin/env bash
# Hermetic tests for host-config.py (real YAML, fail-closed) and stow.sh gating.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp -a "$root/." "$tmp/repo/"
rm -rf "$tmp/repo/.git"
cd "$tmp/repo"
export HOME="$tmp/home"
mkdir -p "$HOME"
export PATH="$tmp/fakebin:$PATH"
mkdir -p "$tmp/fakebin"
printf '#!/bin/sh\necho minilap\n' > "$tmp/fakebin/hostname"
chmod +x "$tmp/fakebin/hostname"

# 1. Follow with inline comment parsed correctly
printf 'follow: staging # canary\n' >> hosts/minilap/host.yaml
# last matching key wins? replace instead
sed -i 's/^follow:.*/follow: staging # canary/' hosts/minilap/host.yaml
[[ "$(python3 scripts/host-config.py --host minilap follow)" == "staging" ]] || { echo "FAIL: follow comment not stripped"; exit 1; }

# 2. Malformed YAML fails closed
cp hosts/minilap/host.yaml "$tmp/good.yaml"
printf 'bad: [unclosed\n' >> hosts/minilap/host.yaml
if python3 scripts/host-config.py --host minilap follow >/dev/null 2>&1; then
  echo "FAIL: malformed host.yaml accepted"; exit 1
fi
cp "$tmp/good.yaml" hosts/minilap/host.yaml

# 3. stow.sh refuses without --yes; --help works
if ./scripts/stow.sh >/dev/null 2>&1; then echo "FAIL: stow.sh applied without --yes"; exit 1; fi
./scripts/stow.sh --help >/dev/null
./scripts/stow.sh --yes git >/dev/null
[[ -f "$HOME/.gitconfig" ]] || { echo "FAIL: .gitconfig not stowed"; exit 1; }
[[ ! -L "$HOME/.config" ]] || { echo "FAIL: directory folded into symlink"; exit 1; }

# 4. Explicit packages list in host.yaml honored
sed -i 's/^follow:.*/follow: main/' hosts/minilap/host.yaml
printf 'packages:\n  - starship\n' >> hosts/minilap/host.yaml
./scripts/stow.sh --yes >/dev/null
[[ -f "$HOME/.config/starship.toml" ]] || { echo "FAIL: starship not stowed from packages list"; exit 1; }
[[ ! -e "$HOME/.tmux.conf" ]] || { echo "FAIL: package outside list was stowed"; exit 1; }

# 5. git package policy: merge-only
if grep -q 'rebase = true' packages/git/.gitconfig; then exit 1; fi
if grep -q 'pull --rebase' packages/git/.gitconfig; then exit 1; fi
grep -q 'rebase = false' packages/git/.gitconfig

echo "PASS: host-config.py fail-closed YAML, stow.sh --yes/--no-folding/packages list, git package merge-only"
