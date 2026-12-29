#!/usr/bin/env bash
###############################################################################
# INSTALL TOOLS — Idempotent, Portable Tool Installer
# Installs all CLI tools, fonts, and development dependencies for the dotfiles
# environment. Designed to be idempotent (safe to re-run) and portable across
# Linux (Debian/Ubuntu) and macOS.
#
# Usage: ./scripts/install-tools.sh
# Source: Adapted from windows-wsl-terminal-customization/ultimate-terminal-setup.sh
###############################################################################

set -euo pipefail

# ── Cleanup handler ──────────────────────────────────────────────────────────
CLEANUP_FILES=()
SUDO_KEEPER_PID=""
cleanup() {
  local code=$?
  if [[ -n "$SUDO_KEEPER_PID" ]]; then
    kill "$SUDO_KEEPER_PID" 2>/dev/null || true
    SUDO_KEEPER_PID=""
  fi
  for f in "${CLEANUP_FILES[@]}"; do
    rm -f "$f" 2>/dev/null || true
  done
  if [ "$code" -ne 0 ] && [ "$code" -ne 130 ]; then
    echo ""
    echo -e "\033[0;31m✗ Installation interrupted or failed (exit code $code)\033[0m"
  fi
  exit "$code"
}
trap cleanup EXIT INT TERM

# ── Args ─────────────────────────────────────────────────────────────────────
DOTFILES_OS=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --os) DOTFILES_OS="$2"; shift 2 ;;
    *)    shift ;;
  esac
done

# ── OS / distro / package-manager detection ──────────────────────────────
# shellcheck disable=SC2034
ARCH="$(uname -m)"
DISTRO_ID=""
DISTRO_LIKE=""
PKG_MGR=""
AUR_HELPER=""

detect_os_kind() {
  if [[ -n "$DOTFILES_OS" ]]; then
    case "$DOTFILES_OS" in
      wsl|linux) echo "linux" ;;
      macos)     echo "macos" ;;
      *) echo "unknown" ;;
    esac
    return
  fi
  case "$(uname -s)" in
    Linux)  echo "linux" ;;
    Darwin) echo "macos" ;;
    *)      echo "unknown" ;;
  esac
}

OS_KIND="$(detect_os_kind)"
if [[ "$OS_KIND" == "linux" ]]; then IS_LINUX=1; IS_MACOS=0;
elif [[ "$OS_KIND" == "macos" ]]; then IS_LINUX=0; IS_MACOS=1;
else
  echo "Unsupported OS: ${DOTFILES_OS:-$(uname -s)}. Expected wsl, linux, or macos."
  exit 1
fi

if [[ "$IS_LINUX" -eq 1 && -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  DISTRO_ID="${ID:-}"
  DISTRO_LIKE="${ID_LIKE:-}"
fi

is_arch_like() { [[ "$DISTRO_ID" == "arch" || "$DISTRO_ID" == "cachyos" || "$DISTRO_ID" == "endeavouros" || "$DISTRO_ID" == "manjaro" || " $DISTRO_LIKE " == *" arch "* ]]; }
is_debian_like() { [[ "$DISTRO_ID" == "debian" || "$DISTRO_ID" == "ubuntu" || "$DISTRO_ID" == "linuxmint" || "$DISTRO_ID" == "pop" || " $DISTRO_LIKE " == *" debian "* || " $DISTRO_LIKE " == *" ubuntu "* ]]; }

if [[ "$IS_MACOS" -eq 1 ]]; then
  PKG_MGR="brew"
elif is_arch_like && command -v pacman &>/dev/null; then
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

if command -v yay &>/dev/null; then AUR_HELPER="yay"; elif command -v paru &>/dev/null; then AUR_HELPER="paru"; fi

as_root() {
  if [[ ${EUID:-$(id -u)} -eq 0 ]]; then "$@"; elif command -v sudo &>/dev/null; then sudo "$@"; else print_err "sudo required but not found: $*"; return 1; fi
}

pkg_install() {
  [[ $# -eq 0 ]] && return 0
  case "$PKG_MGR" in
    pacman) as_root pacman -S --needed --noconfirm "$@" ;;
    apt)    as_root apt-get install -y --no-install-recommends "$@" ;;
    dnf)    as_root dnf install -y "$@" ;;
    zypper) as_root zypper --non-interactive install --no-recommends "$@" ;;
    brew)   brew install "$@" ;;
    *) print_warn "No supported package manager for: $*"; return 1 ;;
  esac
}

# ── Colors ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

print_header() {
  echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${BLUE}  $1${NC}"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_ok()   { echo -e "${GREEN}✓${NC} $1"; }
print_info() { echo -e "${BLUE}ℹ${NC} $1"; }
print_warn() { echo -e "${YELLOW}⚠${NC} $1"; }
print_err()  { echo -e "${RED}✗${NC} $1"; }

cmdexists() { command -v "$1" &>/dev/null; }

# ── Interactive sudo ──────────────────────────────────────────────────────────
request_sudo() {
  if sudo -n true 2>/dev/null; then
    return 0
  fi
  echo -e "\n${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${YELLOW}  Some steps require sudo (package installation, etc.)${NC}"
  echo -e "${YELLOW}  Please enter your password when prompted.${NC}"
  echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
  if ! sudo -v; then
    echo ""
    print_err "Sudo authentication failed. Re-run the script and try again."
    exit 1
  fi
  # Keep sudo ticket alive in background (killed in cleanup)
  while true; do sudo -n true 2>/dev/null; sleep 60; kill -0 "$$" 2>/dev/null || break; done &
  SUDO_KEEPER_PID=$!
}

request_sudo

###############################################################################
# PHASE 1: System Packages
###############################################################################
print_header "Phase 1: System Packages"
print_info "Detected: os=${OS_KIND} distro=${DISTRO_ID:-unknown} pkg_mgr=${PKG_MGR:-none} aur=${AUR_HELPER:-none}"

if [ "$IS_LINUX" -eq 1 ]; then
  case "$PKG_MGR" in
    apt)
      print_info "Updating package lists..."
      as_root apt-get update -qq
      print_info "Installing system packages (apt)..."
      as_root apt-get install -y --no-install-recommends \
        build-essential \
        curl wget git unzip \
        ca-certificates gnupg lsb-release software-properties-common apt-transport-https \
        ripgrep fd-find bat jq \
        tmux btop stow \
        zsh fish direnv fzf make
      ;;
    pacman)
      print_info "Syncing package databases (pacman)..."
      as_root pacman -Sy --noconfirm
      print_info "Installing system packages (pacman)..."
      as_root pacman -S --needed --noconfirm \
        base-devel \
        curl wget git unzip \
        ca-certificates gnupg \
        ripgrep fd bat jq \
        tmux btop stow \
        zsh fish direnv fzf make
      ;;
    dnf)
      print_info "Installing system packages (dnf)..."
      as_root dnf install -y @development-tools curl wget git unzip ca-certificates gnupg2 ripgrep fd-find bat jq tmux btop stow zsh fish direnv fzf make
      ;;
    zypper)
      print_info "Installing system packages (zypper)..."
      as_root zypper --non-interactive install --no-recommends -t pattern devel_basis || true
      as_root zypper --non-interactive install --no-recommends curl wget git unzip ca-certificates gpg2 ripgrep fd bat jq tmux btop stow zsh fish direnv fzf make
      ;;
    *)
      print_warn "No supported Linux package manager detected; skipping system package install"
      ;;
  esac

  # Symlink fd and bat to standard names (Debian/Ubuntu naming)
  if cmdexists fdfind && ! cmdexists fd; then
    as_root ln -sf "$(command -v fdfind)" /usr/local/bin/fd
    print_ok "Symlinked fd-find → fd"
  fi
  if cmdexists batcat && ! cmdexists bat; then
    as_root ln -sf "$(command -v batcat)" /usr/local/bin/bat
    print_ok "Symlinked batcat → bat"
  fi

elif [ "$IS_MACOS" -eq 1 ]; then
  if ! cmdexists brew; then
    print_info "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  print_info "Installing packages via Homebrew..."
  brew install --quiet \
    curl wget git unzip \
    ripgrep fd bat jq \
    tmux btop stow \
    zsh fish direnv fzf make \
    gh lazygit starship zoxide eza \
    git-delta du-dust procs
fi

print_ok "System packages installed"

###############################################################################
# PHASE 2: Nerd Fonts (Linux only — macOS fonts handled differently)
###############################################################################
print_header "Phase 2: Nerd Fonts"

if [ "$IS_LINUX" -eq 1 ]; then
  FONT_DIR="${FONT_DIR:-$HOME/.local/share/fonts}"
  mkdir -p "$FONT_DIR"

  install_nerd_font() {
    local name="$1" url="$2"
    local zip_path="/tmp/${name}.zip"
    if fc-list ":lang=en" 2>/dev/null | grep -qi "${name}" 2>/dev/null; then
      print_info "Font '${name}' already installed, skipping"
      return
    fi
    if find "${FONT_DIR}" -maxdepth 1 -name "${name}*" -print -quit &>/dev/null; then
      print_info "Font '${name}' already present in font dir, skipping"
      return
    fi
    print_info "Downloading ${name} Nerd Font..."
    wget -q "$url" -O "$zip_path"
    unzip -q -o "$zip_path" -d "$FONT_DIR" 2>/dev/null
    rm -f "$zip_path"
    print_ok "${name} installed"
  }

  install_nerd_font "JetBrainsMono" \
    "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
  install_nerd_font "Hack" \
    "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Hack.zip"

  print_info "Rebuilding font cache..."
  fc-cache -f "$FONT_DIR" &>/dev/null
  print_ok "Font cache rebuilt"
  print_warn "Set your terminal font to 'JetBrainsMono Nerd Font Mono' in settings"
else
  print_info "Skipping Nerd Fonts on macOS (use 'brew install --cask font-jetbrains-mono-nerd-font')"
fi

###############################################################################
# PHASE 3: Rust Toolchain
###############################################################################
print_header "Phase 3: Rust Toolchain"

if ! cmdexists cargo; then
  print_info "Installing Rust toolchain..."
  # NOTE: rustup recommends curl | sh — downloading to tmpfile then executing (supply-chain aware)
  tmpfile=$(mktemp)
  CLEANUP_FILES+=("$tmpfile")
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs -o "$tmpfile"
  sh "$tmpfile" -y
  rm -f "$tmpfile"
  # Source for the remainder of this script
  if [ -f "$HOME/.cargo/env" ]; then
    # shellcheck source=/dev/null
    source "$HOME/.cargo/env"
  fi
  print_ok "Rust installed"
else
  print_info "Rust already installed ($(cargo --version))"
fi

###############################################################################
# PHASE 4: CLI Tools (Prebuilt Binaries — fast, no compilation)
###############################################################################
print_header "Phase 4: CLI Tools"

install_binary() {
  local name="$1" url="$2" dest="${3:-/usr/local/bin}"
  if cmdexists "$name"; then
    print_info "${name} already installed, skipping"
    return
  fi
  print_info "Downloading ${name}..."
  local tmpfile; tmpfile=$(mktemp)
  CLEANUP_FILES+=("$tmpfile")
  curl -fsSL "$url" -o "$tmpfile"
  chmod +x "$tmpfile"
  sudo mv "$tmpfile" "${dest}/${name}"
  print_ok "${name} installed"
}

# eza (modern ls)
if ! cmdexists eza; then
  print_info "Installing eza..."
  if [ "$IS_LINUX" -eq 1 ]; then
    case "$PKG_MGR" in
      apt)    as_root apt-get install -y eza 2>/dev/null || true ;;
      pacman) as_root pacman -S --needed --noconfirm eza 2>/dev/null || true ;;
      dnf)    as_root dnf install -y eza 2>/dev/null || true ;;
    esac
    if ! cmdexists eza; then
      print_warn "eza not available via package manager; falling back to cargo..."
      cargo install eza --locked 2>/dev/null || print_warn "eza install failed"
    fi
  else
    brew install eza 2>/dev/null || cargo install eza --locked 2>/dev/null || true
  fi
fi

# zoxide (smart cd) — prefer package manager, then official installer
if ! cmdexists zoxide; then
  print_info "Installing zoxide..."
  if [ "$IS_LINUX" -eq 1 ]; then
    case "$PKG_MGR" in
      pacman) as_root pacman -S --needed --noconfirm zoxide 2>/dev/null || true ;;
      apt)    as_root apt-get install -y zoxide 2>/dev/null || true ;;
      dnf)    as_root dnf install -y zoxide 2>/dev/null || true ;;
    esac
    if ! cmdexists zoxide; then
      tmpfile=$(mktemp)
      if curl -fsSL https://zoxide.joev.io/install.sh -o "$tmpfile" 2>/dev/null && sh "$tmpfile" 2>/dev/null; then
        rm -f "$tmpfile"
        print_ok "zoxide installed"
      else
        rm -f "$tmpfile"
        print_warn "zoxide installer failed, falling back to cargo..."
        cargo install zoxide --locked 2>/dev/null || true
      fi
    fi
  else
    brew install zoxide 2>/dev/null || cargo install zoxide --locked 2>/dev/null || true
  fi
fi

# git-delta (better git diff)
install_via_cargo() {
  local name="$1" pkg="${2:-$1}"
  if cmdexists "$name"; then
    print_info "${name} already installed, skipping"
    return
  fi
  print_info "Installing ${name} via cargo..."
  cargo install "${pkg}" --locked 2>/dev/null || print_warn "${name} install failed"
}

install_via_cargo "delta" "git-delta"
install_via_cargo "dust"  "du-dust"
install_via_cargo "procs"
install_via_cargo "tldr"  "tealdeer"

# tldr cache
if cmdexists tldr; then
  tldr --update 2>/dev/null || true
fi

print_ok "CLI tools installed"

###############################################################################
# PHASE 5: Starship Prompt
###############################################################################
print_header "Phase 5: Starship Prompt"

if ! cmdexists starship; then
  print_info "Installing Starship..."
  tmpfile=$(mktemp)
  curl -fsSL https://starship.rs/install.sh -o "$tmpfile" && sh "$tmpfile" -- -y
  rm -f "$tmpfile"
  print_ok "Starship installed"
else
  print_info "Starship already installed ($(starship --version 2>/dev/null | head -1))"
fi

###############################################################################
# PHASE 6: fzf
###############################################################################
print_header "Phase 6: fzf"

if [ ! -d "$HOME/.fzf" ]; then
  print_info "Installing fzf..."
  git clone --depth 1 https://github.com/junegunn/fzf.git "$HOME/.fzf"
  "$HOME/.fzf/install" --all --no-bash --no-zsh 2>/dev/null || true
  print_ok "fzf installed"
else
  print_info "fzf already installed, skipping"
fi

###############################################################################
# PHASE 7: Lazygit
###############################################################################
print_header "Phase 7: Lazygit"

if ! cmdexists lazygit; then
  if [ "$IS_LINUX" -eq 1 ]; then
    installed_lg=0
    case "$PKG_MGR" in
      pacman)
        print_info "Installing lazygit (pacman)..."
        if as_root pacman -S --needed --noconfirm lazygit 2>/dev/null; then installed_lg=1; fi
        ;;
      dnf)
        print_info "Installing lazygit (dnf/copertura)..."
        if as_root dnf install -y lazygit 2>/dev/null; then installed_lg=1; fi
        ;;
    esac
    if [[ "$installed_lg" -eq 0 ]]; then
      print_info "Installing lazygit (release binary)..."
      lg_ver="$(curl -s https://api.github.com/repos/jesseduffield/lazygit/releases/latest \
        | jq -r '.tag_name' 2>/dev/null | sed 's/^v//')"
      if [[ -z "$lg_ver" || "$lg_ver" == "null" ]]; then
        print_warn "Could not determine lazygit version — skipping"
      else
        case "$ARCH" in
          x86_64|amd64)   lg_arch="x86_64" ;;
          aarch64|arm64)  lg_arch="arm64" ;;
          *) print_warn "Unsupported arch for lazygit: $ARCH — skipping"; lg_arch="" ;;
        esac
        if [[ -n "${lg_arch:-}" ]]; then
          lg_url="https://github.com/jesseduffield/lazygit/releases/latest/download/lazygit_${lg_ver}_Linux_${lg_arch}.tar.gz"
          if curl -fsSL "$lg_url" -o /tmp/lazygit.tar.gz; then
            CLEANUP_FILES+=("/tmp/lazygit.tar.gz")
            tar xf /tmp/lazygit.tar.gz -C /tmp lazygit
            as_root install /tmp/lazygit /usr/local/bin/
            rm -f /tmp/lazygit /tmp/lazygit.tar.gz
            print_ok "lazygit ${lg_ver} installed"
          else
            print_warn "lazygit download failed — skipping"
          fi
        fi
      fi
    fi
  else
    brew install lazygit 2>/dev/null || true
  fi
else
  print_info "lazygit already installed, skipping"
fi

###############################################################################
# PHASE 8: GitHub CLI (if not installed via package manager)
###############################################################################
print_header "Phase 8: GitHub CLI"

if cmdexists gh; then
  print_info "GitHub CLI already installed ($(gh --version 2>/dev/null | head -1))"
else
  if [ "$IS_LINUX" -eq 1 ]; then
    case "$PKG_MGR" in
      pacman)
        print_info "Installing GitHub CLI (pacman)..."
        if as_root pacman -S --needed --noconfirm github-cli; then
          print_ok "GitHub CLI installed"
        else
          print_warn "GitHub CLI install failed"
        fi
        ;;
      apt)
        print_info "Installing GitHub CLI (apt)..."
        curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
          | as_root dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg 2>/dev/null
        as_root chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg
        arch_deb="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
        echo "deb [arch=${arch_deb} signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
          | as_root tee /etc/apt/sources.list.d/github-cli.list > /dev/null
        as_root apt-get update -qq
        as_root apt-get install -y gh
        print_ok "GitHub CLI installed"
        ;;
      dnf)
        print_info "Installing GitHub CLI (dnf)..."
        if as_root dnf install -y gh; then
          print_ok "GitHub CLI installed"
        else
          print_warn "GitHub CLI install failed"
        fi
        ;;
      zypper)
        print_info "Installing GitHub CLI (zypper)..."
        if as_root zypper --non-interactive install gh; then
          print_ok "GitHub CLI installed"
        else
          print_warn "GitHub CLI install failed"
        fi
        ;;
      *)
        print_warn "No supported package manager for GitHub CLI; install manually"
        ;;
    esac
  else
    brew install gh 2>/dev/null || true
  fi
fi

###############################################################################
# PHASE 9: Docker
###############################################################################
print_header "Phase 9: Docker"

if cmdexists docker; then
  print_info "Docker already installed ($(docker --version 2>/dev/null))"
else
  if [ "$IS_LINUX" -eq 1 ]; then
    print_info "Installing Docker..."
    curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
    CLEANUP_FILES+=("/tmp/get-docker.sh")
    sudo sh /tmp/get-docker.sh
    sudo usermod -aG docker "$USER"
    rm -f /tmp/get-docker.sh
    print_ok "Docker installed"
    print_warn "Log out and back in for Docker group membership"
  else
    print_info "Docker Desktop for macOS: https://docs.docker.com/desktop/install/mac-install/"
  fi
fi

###############################################################################
# PHASE 10: mise (Universal Version Manager)
###############################################################################
print_header "Phase 10: mise"

if ! cmdexists mise; then
  print_info "Installing mise..."
  tmpfile=$(mktemp)
  curl -fsSL https://mise.run -o "$tmpfile" && sh "$tmpfile"
  rm -f "$tmpfile"
  print_ok "mise installed"
else
  print_info "mise already installed, skipping"
fi

###############################################################################
# PHASE 11: NVM + Node.js
###############################################################################
print_header "Phase 11: NVM + Node.js"

if [ ! -d "$HOME/.nvm" ]; then
  print_info "Installing NVM..."
  tmpfile=$(mktemp)
  curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.16/install.sh -o "$tmpfile" && bash "$tmpfile"
  rm -f "$tmpfile"
  print_ok "NVM installed"
else
  print_info "NVM already installed, skipping"
fi

export NVM_DIR="$HOME/.nvm"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && source "$NVM_DIR/nvm.sh"
if cmdexists nvm; then
  if ! nvm ls 24 &>/dev/null 2>&1; then
    print_info "Installing Node.js 24..."
    nvm install 24 && nvm alias default 24
    print_ok "Node.js 24 installed"
  else
    print_info "Node.js 24 already installed, skipping"
  fi
fi

###############################################################################
# PHASE 12: tmux TPM
###############################################################################
print_header "Phase 12: tmux TPM"

if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  print_info "Installing Tmux Plugin Manager..."
  git clone --quiet https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
  print_ok "TPM installed"
else
  print_info "TPM already installed, skipping"
fi

###############################################################################
# DONE
###############################################################################
print_header "Installation Complete"

echo -e "${GREEN}All tools installed successfully!${NC}\n"
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. ${CYAN}Stow dotfiles:           ./scripts/stow.sh${NC}"
echo -e "  2. ${CYAN}Or full bootstrap:       ./install.sh${NC}"
echo -e "  3. ${CYAN}Reload:                  exec \$SHELL${NC}"
echo ""
