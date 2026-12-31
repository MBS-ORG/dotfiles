#!/usr/bin/env bash
# Hermetic tests for capture policy: allowlist, index safety, untracked/rename,
# self-disabling flags, secret scanning. Only local bare origin + temp HOME.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/run"
cat > "$tmp/bin/hostname" <<'EOF'
#!/usr/bin/env bash
echo minilap
EOF
chmod +x "$tmp/bin/hostname"
export PATH="$tmp/bin:$PATH"
export HOME="$tmp/home" GIT_CONFIG_GLOBAL="$tmp/home/.gitconfig" GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$tmp/home/.config" XDG_DATA_HOME="$tmp/home/.local/share" XDG_CACHE_HOME="$tmp/home/.cache"
# Isolate flock lock dir so nested push-changes.sh cannot hit the real host lock.
export XDG_RUNTIME_DIR="$tmp/run"
export GIT_AUTHOR_NAME=Verify GIT_AUTHOR_EMAIL=verify@example.invalid GIT_COMMITTER_NAME=Verify GIT_COMMITTER_EMAIL=verify@example.invalid

mkdir -p "$tmp/src"
cp -a "$root/." "$tmp/src/"
rm -rf "$tmp/src/.git"
git -C "$tmp/src" init -q -b machine/minilap
git -C "$tmp/src" add -A
git -C "$tmp/src" commit -qm "base"
git clone --bare -q "$tmp/src" "$tmp/origin.git"

fresh() {
  rm -rf "$1"
  git clone -q "$tmp/origin.git" "$1"
  git -C "$1" config --local core.hooksPath .githooks
  cd "$1"
}
inject_ghp() { python3 -c 'import sys; open(sys.argv[1],"a").write("\n# test: ghp_" + "A"*36 + "\n")' "$1"; }

# 1. Pre-staged disallowed path must not be committed; real index preserved.
fresh "$tmp/c1"
mkdir -p .github
echo "disallowed" > .github/evil.yml
git add .github/evil.yml
echo "# allowed" >> packages/starship/.config/starship.toml
./scripts/push-changes.sh > "$tmp/c1.out" 2>&1
git show --pretty= --name-only HEAD | grep -qx packages/starship/.config/starship.toml
if git show --pretty= --name-only HEAD | grep -q '^\.github/evil.yml$'; then exit 1; fi
git diff --cached --name-only | grep -qx .github/evil.yml

# 2. Untracked allowed file is captured.
fresh "$tmp/c2"
echo "new" > hosts/minilap/newconf.txt
./scripts/push-changes.sh > "$tmp/c2.out" 2>&1
git show --pretty= --name-only HEAD | grep -qx hosts/minilap/newconf.txt

# 3. Plain mv is captured as delete + add.
fresh "$tmp/c3"
mv packages/yazi/.config/yazi/yazi.toml packages/yazi/.config/yazi/yazi2.toml
./scripts/push-changes.sh > "$tmp/c3.out" 2>&1
git show --no-renames --pretty= --name-only HEAD | grep -qx packages/yazi/.config/yazi/yazi.toml
git show --no-renames --pretty= --name-only HEAD | grep -qx packages/yazi/.config/yazi/yazi2.toml

# 4. Secret scan failure must NOT wipe the user's real index.
fresh "$tmp/c4"
inject_ghp packages/starship/.config/starship.toml
git add packages/starship/.config/starship.toml
rc=0; ./scripts/push-changes.sh > "$tmp/c4.out" 2>&1 || rc=$?
[[ $rc -ne 0 ]]
git diff --cached --name-only | grep -qx packages/starship/.config/starship.toml

# 5. Self-disabling flags in working-tree host.yaml cannot weaken policy.
fresh "$tmp/c5"
sed -i 's/allowlisted_paths_only: true/allowlisted_paths_only: false/; s/require_secret_scan: true/require_secret_scan: false/' hosts/minilap/host.yaml
mkdir -p .github; echo "disallowed" > .github/evil.yml
inject_ghp packages/starship/.config/starship.toml
rc=0; ./scripts/push-changes.sh > "$tmp/c5.out" 2>&1 || rc=$?
[[ $rc -ne 0 ]]
if git show --pretty= --name-only HEAD | grep -q '^\.github/evil.yml$'; then exit 1; fi

# 6. Working-tree policy edit cannot broaden allowlist.
fresh "$tmp/c6"
printf '.github/*\n' >> policy/allowed-paths.txt
mkdir -p .github; echo "disallowed" > .github/evil.yml
./scripts/push-changes.sh > "$tmp/c6.out" 2>&1
if git show --pretty= --name-only HEAD | grep -q '^\.github/evil.yml$'; then exit 1; fi

echo "PASS: capture policy (allowlist, index safety, untracked, rename, secrets, HEAD-only policy)"
