# Dotfiles — GitOps Platform

> Stow-managed, multi-machine dotfiles platform with a GitOps branch hierarchy.  
> Repo: [https://github.com/MBS-ORG/dotfiles](https://github.com/MBS-ORG/dotfiles)

## Doc Map

- **[README.md](README.md)** — Execution and operations
- **[AGENT.md](AGENT.md)** — Agent rules and guardrails
- **[docs/architecture/](docs/architecture/)** — ADRs and design decisions
- **[docs/src/](docs/src/)** — Historical design provenance (not current status)

## Quick Start

### One-command bootstrap

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/MBS-ORG/dotfiles/main/scripts/bootstrap.sh)
```

### Manual install

```bash
git clone https://github.com/MBS-ORG/dotfiles.git ~/.config/dotfiles
cd ~/.config/dotfiles
./scripts/bootstrap.sh
```

### Bootstrap flags

| Flag | Description |
|------|-------------|
| `--help` | Show help |
| `--dry-run` | Log what would happen, don't execute |
| `--desktop` | Full desktop setup (fonts, KDE, GUI tools) |
| `--headless` | Server/SSH-only setup (minimal deps) |

## Architecture

### Core Principles

1. **Three kinds of state, never conflated** — Desired state in `main`/`staging`. Runtime state only on machine. Observed state compared against desired, never committed.
2. **Branches are workflow, not configuration** — Host manifest determines config. Branches control when/how changes move.
3. **Enforcement is server-side** — Branch protection survives deleted hooks or `--no-verify`. Client hooks are convenience only.
4. **Every script is idempotent** — Running 3 times produces 0 unintended changes on runs 2 and 3.
5. **Machine → Git is opt-in and reviewed** — Drift discovery automatic; capture requires explicit step with allow-list, never blanket `git add .`

### Repository Tree

```
dotfiles/
├── packages/            # Stow packages ONLY
├── manifests/           # dpkg.txt, flatpak.txt — sibling of packages/
├── hosts/<id>/host.yaml # one file per machine
├── scripts/             # bootstrap, stow, validate, pull-updates, push-changes, dotctl
├── policy/              # allowed-paths.txt, secret-scan.sh
├── tests/               # validation tests
├── docs/
│   ├── src/             # historical/provenance
│   └── architecture/    # ADRs
├── .github/workflows/
├── .githooks/
├── state/               # gitignored
├── .gitignore
├── .stow-local-ignore
└── README.md
```

### Branch Hierarchy

```
feature/*  ──PR + required check──▶  staging  ──PR + required check──▶  main
machine/<host>  (direct push, allow-listed paths; merge from base, never rebase after push)
```

Promotion: `feature/* → staging` (PR), `staging → main` (PR), back-merge `main` into `staging` to avoid divergence.

## Commands

```bash
./scripts/dotctl status           # Status
./scripts/dotctl drift            # Drift report (no git touch)
./scripts/bootstrap.sh --dry-run  # Dry run
./scripts/stow.sh                 # Stow packages
./scripts/validate.sh             # Validate
./scripts/pull-updates.sh         # Sync (merge-based)
./scripts/push-changes.sh         # Safe push (machine branch only)
```

## Packages

Each directory under `packages/` is a GNU Stow package that mirrors `$HOME` exactly.

| Package | Target |
|---------|--------|
| agent/ | `~/.config/agent/` |
| bash/ | `~/.bashrc`, `~/.profile` |
| bin/ | `~/.local/bin/` |
| cursor/ | `~/.config/Cursor/User/` |
| fish/ | `~/.config/fish/` |
| gh/ | `~/.config/gh/` |
| git/ | `~/.gitconfig` |
| kde/ | `~/.config/` (KDE files) |
| opencode/ | `~/.config/opencode/` |
| pam/ | `~/.pam_environment` |
| ripgrep/ | `~/.ripgreprc` |
| starship/ | `~/.config/starship.toml` |
| tmux/ | `~/.tmux.conf` |
| vscode/ | `~/.config/Code/User/` |
| windows-terminal/ | Windows Terminal (manual import) |
| yazi/ | `~/.config/yazi/` |
| zsh/ | `~/.zshenv`, `~/.config/zsh/` |

## Post-install

- [ ] Restart shell or `exec zsh`
- [ ] Run `./scripts/validate.sh`
- [ ] Check `./scripts/dotctl status`
