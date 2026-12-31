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
  --help       Show this help
  --dry-run    Simulate without making changes
  --desktop    Full desktop setup (fonts, KDE, GUI tools)
  --headless   Server/SSH-only setup (minimal deps)
  --enable-timers  Install systemd user timer units (does NOT enable by default)
  --apply-stow     Explicitly stow packages into $HOME (OFF by default; protects live config)
USAGE
        exit 0
        ;;
      --dry-run) DRY_RUN=true ;;
      --desktop) DESKTOP=true ;;
      --headless) ;;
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

ensure_deps() {
  local os="${OS:-$(detect_os)}"
  info "Detected OS: ${os} (WSL_DISTRO_NAME=${WSL_DISTRO_NAME:-unset})"

  case "$os" in
    omarchy)
      # Never run pacman -Syu from bootstrap on Omarchy: whole-system upgrades
      # are the user's decision and break running desktops mid-session.
      info "Omarchy/Arch: skipping system package installs; install missing tools with 'omarchy install' or pacman -S --needed yourself."
      ;;
    wsl|linux)
      local pkgs=(git stow zsh bash tmux ripgrep curl)
      if $DESKTOP; then pkgs+=(fonts-firacode); fi
      run sudo apt-get update -qq
      run sudo apt-get install -y --no-install-recommends "${pkgs[@]}"
      ;;
    macos)
      local pkgs=(git stow zsh bash tmux ripgrep curl)
      run brew update
      run brew install "${pkgs[@]}"
      ;;
    *)
      warn "Unknown OS — assuming stow, zsh, git are available"
      ;;
  esac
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
  follow="$(python3 "${REPO_DIR}/scripts/host-config.py" --host "${hostname}" follow)"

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
      grep -q "^${zsh_path}$" /etc/shells 2>/dev/null || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null || true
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
  echo "═══════════════════════════════════════════════════════════════"
  info "Dotfiles Bootstrap (GitOps)"
  echo "═══════════════════════════════════════════════════════════════"
  info "Repo: ${REPO_URL}"
  info "Target: ${REPO_DIR}"

  ensure_step "install dependencies" ensure_deps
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
