# Dotfiles — GitOps Platform

> Stow-managed, multi-machine dotfiles platform with a GitOps branch hierarchy.  
> Repo: [https://github.com/MBS-ORG/dotfiles](https://github.com/MBS-ORG/dotfiles)

## Doc Map

- **[README.md](README.md)** — Execution and operations (this file)
- **[AGENTS.md](AGENTS.md)** — Canonical agent rules, desired state, CI/CD, formats
- **[docs/architecture/](docs/architecture/)** — ADRs (design decisions)
- **[docs/branches/](docs/branches/)** — Branch runbooks (`main.md`, `staging.md`); machine runbook lives at `hosts/<id>/RUNBOOK.md`
- **[docs/src/](docs/src/)** — Historical design provenance (not current status)

> Root `README.md` and `AGENTS.md` are shared verbatim across branches so `machine/<host>` merges from upstream stay conflict-free. Branch-specific procedures live in the runbooks above.

## Desired State (summary)

- `main` = production/desired state (tags/releases cut here).
- `staging` = integration + test ring (configure/test before promoting to main).
- `machine/<hostname>` = per-host deployment/sync + snapshot anchor; follows `origin/<follow>` by **merge** (never rebase).
- `feature/*|fix/*|docs/*|chore/*` = short-lived PR branches.
- Drift is read-only discovery; capture is explicit and policy-gated. **No live config is overwritten unless explicitly requested.**

## Branch Scope & Rules

| Branch | Purpose | Allowed changes | Enforcement / rules |
|--------|---------|-----------------|---------------------|
| `main` | Production desired state; release tags cut here | Reviewed merges from `staging` only | `main-protect`: PR + `validate`, no force-push/deletion; back-merge into `staging` |
| `staging` | Integration + test ring (canary) | PR merges from short-lived branches; docs/config tests | `staging-protect`: PR + `validate`, no force-push/deletion; promote to `main` via PR |
| `machine/<host>` | Per-host live-state sync, drift view, policy-gated capture, snapshot anchor | Host config, timer state, allow-listed live config (`packages/*`, `manifests/*`, `hosts/*`) | `machine-protect`: no force-push/deletion, fast-forward push allowed; merge `origin/<follow>` (never rebase); no auto-stow; never merged wholesale into `main`/`staging` |
| `feature/*`, `fix/*`, `docs/*`, `chore/*` | Short-lived change branches | Scoped tooling/docs/policy changes | PR to `staging` + `validate`; delete after merge |

See `AGENTS.md` for mandatory agent rules and formats, and `docs/branches/main.md`, `docs/branches/staging.md`, or `hosts/<id>/RUNBOOK.md` for branch-specific procedures.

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
./scripts/install-timers.sh      # installs units targeting this clone (does NOT enable)
```

## Live Sync & E2E

- Recommended go-live: **pull timer ON** (auto fetch + merge from `origin/<follow>`, no stow), **capture timer OFF** (manual reviewed capture via `./scripts/dotctl capture`).
- Before enabling timers on a host: `./scripts/install-timers.sh`, then `./scripts/dotctl timers start pull` (updates `hosts/<id>/host.yaml` and enables `dotfiles-pull.timer`).
- Full host procedure and E2E checklist: `hosts/<id>/RUNBOOK.md` (on machine branches).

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
