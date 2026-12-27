# Dotfiles — GitOps Platform

> Stow-managed, multi-machine dotfiles platform with a GitOps branch hierarchy.  
> Repo: [https://github.com/MBS-ORG/dotfiles](https://github.com/MBS-ORG/dotfiles)

## Doc Map

- **[README.md](README.md)** — Execution and operations (this file)
- **[AGENTS.md](AGENTS.md)** — Canonical agent rules, desired state, CI/CD, formats
- **[AGENT.md](AGENT.md)** — Pointer to `AGENTS.md`
- **[docs/architecture/](docs/architecture/)** — ADRs (design decisions)
- **[docs/src/](docs/src/)** — Historical design provenance (not current status)

## Desired State (summary)

- `main` = production/desired state (tags/releases cut here).
- `staging` = integration + test ring (configure/test before promoting to main).
- `machine/<hostname>` = per-host deployment/sync + snapshot anchor; follows `origin/<follow>` by **merge** (never rebase).
- `feature/*|fix/*|docs/*|chore/*` = short-lived PR branches.
- Drift is read-only discovery; capture is explicit and policy-gated. **No live config is overwritten unless explicitly requested.**

## Quick Start

```bash
# Inspect (safe)
git clone https://github.com/MBS-ORG/dotfiles.git ~/.config/dotfiles
cd ~/.config/dotfiles
./scripts/bootstrap.sh --dry-run

# Bootstrap (explicit; stow happens only when you run it)
./scripts/bootstrap.sh
```

Bootstrap flags: `--help`, `--dry-run`, `--desktop`, `--headless`, `--enable-timers` (installs systemd user units only; does **not** enable them).

## Per-Host Config (single source of truth)

`hosts/<id>/host.yaml` (template: `hosts/_template/host.yaml`):

```yaml
id: <hostname>
platform: linux|windows
environment: native|wsl|vm|container
follow: main            # or staging (canary)
timers:
  pull:    { enabled: true,  schedule: hourly }   # auto pull+merge from origin/<follow>
  capture: { enabled: false, schedule: hourly }   # policy-gated capture; OFF by default
sync:
  auto_stow: false      # never apply repo over live $HOME automatically
  push_on_capture: true
safety:
  protect_live_config: true
  require_secret_scan: true
  allowlisted_paths_only: true
```

## Commands

```bash
./scripts/dotctl status           # effective config/status (read-only)
./scripts/dotctl config           # show host config
./scripts/dotctl drift            # drift report (read-only)
./scripts/dotctl sync             # fetch + merge origin/<follow> (no stow by default)
./scripts/dotctl capture          # policy-gated commit+push (machine branch only)
./scripts/dotctl apply            # explicit stow (ONLY when you ask)
./scripts/dotctl verify           # run validation
./scripts/dotctl timers status|apply|start|stop [pull|capture]
```

## CI/CD

- **Required PR gate:** `CI` workflow (`.github/workflows/ci.yml`), job **`validate`** on PRs/pushes to `main` and `staging` (single required check name).
- **Release:** `.github/workflows/release.yml` on push to `main` (after PR merge) -> tags `vYYYY.MM.DD-<shortsha>`.
- **Scheduled:** `weekly-matrix.yml`, `deploy-smoke.yml`.

## Branch & Promotion Flow

```
feature/*  ──PR + validate──▶  staging  ──PR + validate──▶  main
                                      ▲                        │
                                      └──── back-merge ────────┘
machine/<host> follows origin/<follow> by MERGE (default follow=main). Never merged wholesale into main.
```

## Safety Rules

- Never commit secrets; `policy/secret-scan.sh` scans staged diffs.
- Never `git add .` / unscoped `git add -u` in automation.
- Never rebase a pushed machine branch. Merge only.
- Never overwrite live `$HOME` config unless explicitly requested.
- `manifests/` stays at repo root (never under `packages/`).

## Repository Tree

```
dotfiles/
├── packages/            # Stow packages ONLY
├── manifests/           # dpkg.txt, flatpak.txt — sibling of packages/
├── hosts/               # per-host host.yaml (+ _template)
├── scripts/             # bootstrap, stow, validate, pull/push, dotctl, timers
├── policy/              # allowed-paths.txt, secret-scan.sh
├── tests/               # validation tests
├── docs/architecture/   # ADRs
├── .github/workflows/   # ci, release, weekly-matrix, deploy-smoke
├── .githooks/           # wired via core.hooksPath
└── state/               # gitignored runtime cache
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

## Formats

- Commits: `feat|fix|docs|refactor|chore|test|ci: <short imperative>` (auto-capture: `auto(<host>): sync YYYY-MM-DD HH:MM`)
- Tags: release `vYYYY.MM.DD-<shortsha>`; snapshot `snapshot/<host>/YYYY-MM-DD[-HHMM]`
- PRs: title same as commit; body `What / Why / Validation / Risk-Rollback`
