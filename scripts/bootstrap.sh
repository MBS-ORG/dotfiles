#!/usr/bin/env bash
set -euo pipefail

# ── Logging ──────────────────────────────────────────────────────────────
info()  { printf "\033[1;34m[INFO]\033[0m  %s\n" "$*"; }
warn()  { printf "\033[1;33m[WARN]\033[0m  %s\n" "$*"; }
error() { printf "\033[1;31m[ERROR]\033[0m %s\n" "$*" >&2; }
ok()    { printf "\033[1;32m[OK]\033[0m    %s\n" "$*"; }

# ── Defaults ─────────────────────────────────────────────────────────────
DRY_RUN=false
DESKTOP=false
HEADLESS=false
INSTALL_MANIFESTS=false
ENABLE_TIMERS=false
APPLY_STOW=false
REPO_URL="https://github.com/MBS-ORG/dotfiles.git"
REPO_DIR="${HOME}/.config/dotfiles"

# ── Args ─────────────────────────────────────────────────────────────────
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --help)
        cat << 'USAGE'
Usage: bootstrap.sh [OPTIONS]

Options:
  --help               Show this help
  --dry-run            Simulate without making changes
  --desktop            Full desktop setup (desktop font package)
  --headless           Server/SSH-only setup (minimal deps)
  --install-manifests  Install packages from manifests/<platform> (opt-in; base deps only by default)
  --enable-timers      Install systemd user timer units (does NOT enable by default)
  --apply-stow         Explicitly stow packages into $HOME (OFF by default; protects live config)
USAGE
        exit 0
        ;;
      --dry-run) DRY_RUN=true ;;
      --desktop) DESKTOP=true ;;
      --headless) HEADLESS=true ;; # explicit minimal mode (default behavior)
      --install-manifests) INSTALL_MANIFESTS=true ;;
      --enable-timers) ENABLE_TIMERS=true ;;
      --apply-stow) APPLY_STOW=true ;;
      *) error "Unknown option: $1"; exit 1 ;;
    esac
    shift
  done
}

run() {
  if $DRY_RUN; then
    info "[DRY-RUN]" "$@"
  else
    info "$@"
    "$@"
  fi
}

ensure_step() {
  local desc="$1"
  shift
  info "ensure: $desc"
  if $DRY_RUN; then
    info "[DRY-RUN]" "$@"
  else
    "$@"
  fi
}

# ── Platform / package-manager detection ────────────────────────────────
OS="unknown"
DISTRO_ID=""
DISTRO_LIKE=""
PKG_MGR=""
AUR_HELPER=""

detect_os() {
  case "$(uname -s)" in
    Linux)
      if [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qi microsoft /proc/version 2>/dev/null; then
        echo "wsl"
      elif [[ -d "${HOME}/.config/omarchy" ]] || command -v omarchy >/dev/null 2>&1 || grep -qi '^ID=arch' /etc/os-release 2>/dev/null; then
        echo "omarchy"
      else
        echo "linux"
      fi
      ;;
    Darwin) echo "macos" ;;
    *)      echo "unknown" ;;
  esac
}

detect_distro() {
  DISTRO_ID=""
  DISTRO_LIKE=""
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    DISTRO_ID="${ID:-}"
    DISTRO_LIKE="${ID_LIKE:-}"
  fi
}

is_arch_like() {
  [[ "$DISTRO_ID" == "arch" || "$DISTRO_ID" == "cachyos" || "$DISTRO_ID" == "endeavouros" || "$DISTRO_ID" == "manjaro" || " $DISTRO_LIKE " == *" arch "* ]]
}

is_debian_like() {
  [[ "$DISTRO_ID" == "debian" || "$DISTRO_ID" == "ubuntu" || "$DISTRO_ID" == "linuxmint" || "$DISTRO_ID" == "pop" || " $DISTRO_LIKE " == *" debian "* || " $DISTRO_LIKE " == *" ubuntu "* ]]
}

detect_aur_helper() {
  AUR_HELPER=""
  if command -v yay &>/dev/null; then
    AUR_HELPER="yay"
  elif command -v paru &>/dev/null; then
    AUR_HELPER="paru"
  fi
}

as_root() {
  if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
    "$@"
  elif command -v sudo &>/dev/null; then
    sudo "$@"
  else
    error "sudo required but not found: $*"
    return 1
  fi
}

detect_pkg_mgr() {
  PKG_MGR=""
  case "$OS" in
    macos)
      command -v brew &>/dev/null && PKG_MGR="brew"
      ;;
    wsl|linux)
      if is_arch_like && command -v pacman &>/dev/null; then
        PKG_MGR="pacman"
      elif is_debian_like && command -v apt-get &>/dev/null; then
        PKG_MGR="apt"
      elif command -v pacman &>/dev/null; then
        PKG_MGR="pacman"
      elif command -v apt-get &>/dev/null; then
        PKG_MGR="apt"
      elif command -v dnf &>/dev/null; then
        PKG_MGR="dnf"
      elif command -v zypper &>/dev/null; then
        PKG_MGR="zypper"
      elif command -v brew &>/dev/null; then
        PKG_MGR="brew"
      fi
      ;;
  esac
}

pkg_update() {
  case "$PKG_MGR" in
    pacman) info "pacman: will refresh DB during install (single transaction)" ;;
    apt)    run as_root apt-get update -qq ;;
    dnf)    run as_root dnf makecache -q ;;
    zypper) run as_root zypper --non-interactive refresh ;;
    brew)   run brew update ;;
    "")     warn "No supported package manager detected; skipping package update" ;;
    *)      warn "Unsupported package manager: $PKG_MGR" ;;
  esac
}

pkg_install() {
  # Install named packages for the current manager. Args are logical package
  # names already mapped for the target manager.
  [[ $# -eq 0 ]] && return 0
  case "$PKG_MGR" in
    pacman) run as_root pacman -Sy --needed --noconfirm "$@" ;;
    apt)    run as_root apt-get install -y --no-install-recommends "$@" ;;
    dnf)    run as_root dnf install -y "$@" ;;
    zypper) run as_root zypper --non-interactive install --no-recommends "$@" ;;
    brew)   run brew install "$@" ;;
    "")
      warn "No supported package manager detected; cannot install: $*"
      warn "Install these manually, then re-run bootstrap."
      return 1
      ;;
    *) warn "Unsupported package manager: $PKG_MGR"; return 1 ;;
  esac
}

map_base_packages() {
  # Echo base packages for the current manager (space-separated).
  case "$PKG_MGR" in
    pacman|apt|dnf|zypper|brew)
      echo "git stow zsh bash tmux ripgrep curl"
      ;;
    *) echo "git stow zsh bash tmux ripgrep curl" ;;
  esac
}

map_desktop_packages() {
  # Echo optional desktop packages for the current manager.
  case "$PKG_MGR" in
    apt)    echo "fonts-firacode" ;;
    pacman) echo "ttf-fira-code" ;;
    dnf)    echo "fira-code-fonts" ;;
    zypper) echo "fira-code-fonts" ;;
    brew)   echo "" ;; # macOS font install uses casks; skip in bootstrap
    *)      echo "" ;;
  esac
}

ensure_deps() {
  OS="$(detect_os)"
  detect_distro
  detect_pkg_mgr
  detect_aur_helper

  info "Detected OS: ${OS} (distro=${DISTRO_ID:-unknown} like=${DISTRO_LIKE:-unknown} pkg_mgr=${PKG_MGR:-none} aur=${AUR_HELPER:-none} WSL_DISTRO_NAME=${WSL_DISTRO_NAME:-unset})"

  if [[ "$OS" == "omarchy" ]]; then
    # Never run pacman -Syu from bootstrap on Omarchy: whole-system upgrades
    # are the user's decision and break running desktops mid-session.
    info "Omarchy/Arch: skipping system package installs; install missing tools with 'omarchy install' or pacman -S --needed yourself."
    return 0
  fi

  if [[ -z "$PKG_MGR" ]]; then
    warn "No supported package manager found. Assuming required tools are installed."
    warn "Supported managers: pacman(+yay/paru), apt-get, dnf, zypper, brew."
    return 0
  fi

  local -a pkgs=()
  local p
  # shellcheck disable=SC2207
  pkgs=($(map_base_packages))
  if $DESKTOP; then
    # shellcheck disable=SC2207
    local -a desktop_pkgs=($(map_desktop_packages))
    for p in "${desktop_pkgs[@]}"; do
      [[ -n "$p" ]] && pkgs+=("$p")
    done
  fi

  pkg_update
  pkg_install "${pkgs[@]}"

  if $INSTALL_MANIFESTS; then
    install_manifests
  else
    info "Manifest install skipped (base deps only). Use --install-manifests to opt in."
  fi
}

install_manifest_file() {
  local file="$1" kind="$2"
  [[ -f "$file" ]] || { info "No ${kind} manifest at ${file}; skipping"; return 0; }
  # Read non-empty, non-comment lines.
  local -a items=()
  mapfile -t items < <(grep -Ev '^\s*(#|$)' "$file" || true)
  [[ ${#items[@]} -eq 0 ]] && { info "${kind} manifest is empty; skipping"; return 0; }
  info "Installing ${#items[@]} package(s) from ${file}"

  case "$kind" in
    pacman)
      if [[ "$PKG_MGR" != "pacman" ]]; then
        warn "pacman manifest present but pacman not active; skipping ${file}"; return 0
      fi
      # --needed keeps it idempotent; manifests are explicit.
      run as_root pacman -Sy --needed --noconfirm -- "${items[@]}"
      ;;
    aur)
      if [[ -z "$AUR_HELPER" ]]; then
        warn "AUR manifest present but no yay/paru found; skipping ${file}"
        warn "Install yay or paru, then re-run with --install-manifests."
        return 0
      fi
      # AUR helpers must not run as root.
      if $DRY_RUN; then
        info "[DRY-RUN] $AUR_HELPER -S --needed --noconfirm -- ${items[*]}"
      else
        info "$AUR_HELPER -S --needed --noconfirm -- <${#items[@]} packages>"
        "$AUR_HELPER" -S --needed --noconfirm -- "${items[@]}"
      fi
      ;;
    dpkg)
      if [[ "$PKG_MGR" != "apt" ]]; then
        warn "dpkg manifest present but apt not active; skipping ${file}"; return 0
      fi
      run as_root apt-get install -y --no-install-recommends -- "${items[@]}"
      ;;
    brew)
      if [[ "$PKG_MGR" != "brew" ]]; then
        warn "brew manifest present but brew not active; skipping ${file}"; return 0
      fi
      run brew install "${items[@]}"
      ;;
    flatpak)
      if ! command -v flatpak &>/dev/null; then
        warn "flatpak manifest present but flatpak not installed; skipping ${file}"; return 0
      fi
      if $DRY_RUN; then
        info "[DRY-RUN] flatpak install -y -- ${items[*]}"
      else
        local app
        for app in "${items[@]}"; do
          run flatpak install -y --noninteractive "$app" || warn "flatpak install failed for $app (continuing)"
        done
      fi
      ;;
    *) warn "Unknown manifest kind '$kind' for $file; skipping" ;;
  esac
}

install_manifests() {
  local mdir="${REPO_DIR}/manifests"
  if [[ ! -d "$mdir" ]]; then
    warn "No manifests directory at ${mdir}; skipping manifest install"
    return 0
  fi
  info "Installing from manifests (opt-in; platform=${PKG_MGR:-unknown})"
  case "$PKG_MGR" in
    pacman)
      install_manifest_file "${mdir}/pacman.txt" "pacman"
      install_manifest_file "${mdir}/aur.txt" "aur"
      ;;
    apt)
      install_manifest_file "${mdir}/dpkg.txt" "dpkg"
      ;;
    brew)
      install_manifest_file "${mdir}/brew.txt" "brew"
      ;;
  esac
  # Flatpak is cross-distro (opt-in, desktop-oriented).
  if $DESKTOP || $INSTALL_MANIFESTS; then
    install_manifest_file "${mdir}/flatpak.txt" "flatpak"
  fi
}

ensure_repo() {
  if [[ -d "${REPO_DIR}/.git" ]]; then
    # Merge-only: never fall back to bare 'git pull' (which rebases under pull.rebase=true).
    run git -C "${REPO_DIR}" fetch --all --prune
    run git -C "${REPO_DIR}" pull --ff-only
  else
    run git clone "${REPO_URL}" "${REPO_DIR}"
  fi
}

ensure_host_manifest() {
  local hostname host_id
  hostname="$(hostname -s | tr '[:upper:]' '[:lower:]')"
  host_id="${hostname}"
  local host_dir="${REPO_DIR}/hosts/${host_id}"
  local host_file="${host_dir}/host.yaml"

  if [[ ! -f "$host_file" ]]; then
    run mkdir -p "$host_dir"
    local template="${REPO_DIR}/hosts/_template/host.yaml"
    if ! $DRY_RUN; then
      if [[ ! -f "$template" ]]; then
        error "Host template missing: ${template}" >&2
        return 1
      fi
      local env="native"
      [[ -n "${WSL_DISTRO_NAME:-}" ]] && env="wsl"
      sed -e "s/^id: HOSTNAME/id: ${host_id}/" \
          -e "s/^environment: native .*/environment: ${env}/" \
          "$template" > "$host_file"
      ok "Created host manifest from template: hosts/${host_id}/host.yaml"
    else
      info "[DRY-RUN] would create hosts/${host_id}/host.yaml from template"
    fi
  else
    info "Host manifest exists: hosts/${host_id}/host.yaml"
  fi
}

ensure_git_hooks() {
  if ! $DRY_RUN; then
    if [[ -d "${REPO_DIR}" ]]; then
      git -C "${REPO_DIR}" config core.hooksPath .githooks
      ok "Set git config core.hooksPath .githooks"
    fi
  else
    info "[DRY-RUN] would set git config core.hooksPath .githooks"
  fi
}

switch_to_machine_branch() {
  local hostname branch follow
  hostname="$(hostname -s | tr '[:upper:]' '[:lower:]')"
  branch="machine/${hostname}"
  # Read follow from the checked-out script's repo root (works in --dry-run too,
  # when REPO_DIR has not been cloned yet).
  local script_root
  script_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  follow="$(python3 "${script_root}/scripts/host-config.py" --host "${hostname}" follow)"

  if ! $DRY_RUN && [[ -d "${REPO_DIR}/.git" ]]; then
    if git -C "${REPO_DIR}" show-ref --verify "refs/remotes/origin/${branch}" &>/dev/null; then
      info "Switching to ${branch}"
      git -C "${REPO_DIR}" checkout "${branch}"
      git -C "${REPO_DIR}" pull --ff-only origin "${branch}"
    elif git -C "${REPO_DIR}" show-ref --verify "refs/remotes/origin/${follow}" &>/dev/null; then
      info "No machine branch found — creating ${branch} from origin/${follow}"
      git -C "${REPO_DIR}" checkout -b "${branch}" "origin/${follow}"
      git -C "${REPO_DIR}" push -u origin "${branch}"
    else
      error "Neither origin/${branch} nor origin/${follow} exists" >&2
      return 1
    fi
  else
    info "[DRY-RUN] would switch/create machine branch ${branch} (follow=${follow})"
  fi
}

run_stow() {
  # Safety: never auto-stow into $HOME by default (protect_live_config).
  if ! $APPLY_STOW; then
    info "Skipping stow (default). Use --apply-stow to apply symlinks explicitly."
    return 0
  fi
  local script="${REPO_DIR}/scripts/stow.sh"
  if [[ -x "$script" ]]; then
    run "$script" --yes
  else
    warn "stow.sh not found — running stow manually"
    for pkg in "${REPO_DIR}"/packages/*/; do
      [[ -d "$pkg" ]] || continue
      name=$(basename "$pkg")
      [[ "$name" == "manifests" ]] && continue
      run stow -R --target="${HOME}" --dir="${REPO_DIR}/packages" "$name" || warn "stow failed for $name — continuing"
    done
  fi
}

install_runtimes() {
  if $DRY_RUN; then
    info "[DRY-RUN] would install runtimes (fnm, rustup)"
    return 0
  fi
  if ! command -v fnm &>/dev/null; then
    bash -c 'tmpfile=$(mktemp) && curl -fsSL https://fnm.vercel.app/install -o "$tmpfile" && bash "$tmpfile" && rm -f "$tmpfile"' || true
  else
    info "fnm already installed"
  fi
  if ! command -v rustup &>/dev/null; then
    bash -c 'tmpfile=$(mktemp) && curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs -o "$tmpfile" && sh "$tmpfile" -y && rm -f "$tmpfile"' || true
  else
    info "rustup already installed"
  fi
}

desktop_setup() {
  $DESKTOP || return 0
  info "Running desktop-specific setup"
  if ! $DRY_RUN && command -v flatpak &>/dev/null; then
    run flatpak update -y || true
  fi
}

change_shell() {
  if $DRY_RUN; then
    info "[DRY-RUN] would change shell to zsh"
    return 0
  fi
  if command -v zsh &>/dev/null; then
    local zsh_path
    zsh_path="$(command -v zsh)"
    if [[ "${SHELL:-}" != "$zsh_path" ]]; then
      grep -q "^${zsh_path}$" /etc/shells 2>/dev/null || echo "$zsh_path" | as_root tee -a /etc/shells >/dev/null || true
      chsh -s "$zsh_path" || true
    else
      info "Shell is already zsh"
    fi
  else
    warn "zsh not installed — skipping shell change"
  fi
}

verify() {
  info "Running verification"
  local errors=0
  if ! check_tool zsh;      then warn "  zsh:     MISSING"; ((errors++)) || true; fi
  if ! check_tool git;      then warn "  git:     MISSING"; ((errors++)) || true; fi
  if ! check_tool stow;     then warn "  stow:    MISSING"; ((errors++)) || true; fi
  if ! check_tool tmux;     then warn "  tmux:    MISSING"; ((errors++)) || true; fi
  if ! check_tool rg;       then warn "  ripgrep: MISSING"; ((errors++)) || true; fi
  if ! check_tool curl;     then warn "  curl:    MISSING"; ((errors++)) || true; fi
  if [[ $errors -eq 0 ]]; then
    ok "All checks passed!"
    return 0
  fi
  error "${errors} required tool(s) missing — bootstrap incomplete"
  return 1
}

check_tool() {
  local name="$1"
  if command -v "$name" &>/dev/null; then
    ok "  ${name}: OK"
    return 0
  fi
  return 1
}

main() {
  parse_args "$@"
  # HEADLESS is the default/minimal mode; kept as an explicit, visible flag.
  : "${HEADLESS}"
  echo "═══════════════════════════════════════════════════════════════"
  info "Dotfiles Bootstrap (GitOps)"
  echo "═══════════════════════════════════════════════════════════════"
  info "Repo: ${REPO_URL}"
  info "Target: ${REPO_DIR}"

  # Run detection + package install (internally respects --dry-run via run()).
  info "ensure: install dependencies"
  ensure_deps
  ensure_step "clone/pull repository" ensure_repo
  ensure_step "ensure host manifest" ensure_host_manifest
  ensure_step "wire git hooks (core.hooksPath)" ensure_git_hooks
  switch_to_machine_branch
  run_stow
  ensure_step "install runtimes" install_runtimes
  desktop_setup
  change_shell
  if $ENABLE_TIMERS; then
    ensure_step "install systemd user timers (opt-in)" "${REPO_DIR}/scripts/install-timers.sh"
  else
    info "Timers not installed (use --enable-timers to install units; they remain disabled by default)"
  fi
  ensure_step "verify required tools" verify

  echo "═══════════════════════════════════════════════════════════════"
  ok "Bootstrap complete!"
  echo "═══════════════════════════════════════════════════════════════"
}

main "$@"
