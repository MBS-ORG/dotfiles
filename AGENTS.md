# AGENTS.md — Dotfiles Repo Agent Guide (Canonical)

This is the canonical agent guide for `MBS-ORG/dotfiles`. README is for operations; ADRs are for design rationale.

**Repo:** https://github.com/MBS-ORG/dotfiles  
**Last updated:** 2026-12-27

## 1. Desired state (what we are building)

- **`main`** = production/desired state. Tags/releases cut from `main`.
- **`staging`** = integration + test ring. Customize/configure/test here before promoting to `main`.
- **`machine/<hostname>`** = per-host deployment/sync branch + snapshot anchor. It follows an upstream source by **merge** (never rebase after push).
- **`feature/*` (and `fix/*`, `docs/*`, `chore/*`)** = short-lived change branches. Promote via PR.
- **Drift** is observed automatically/read-only; **capture** into Git is explicit and policy-gated (allow-list + secret scan). No live config is overwritten unless explicitly requested.

## 2. CI/CD pipeline (actual)

- **Required PR gate:** workflow `CI` (`.github/workflows/ci.yml`), job name **`validate`**. Triggers on `push`/`pull_request` to `main` and `staging`. This is the only required check name.
- **Release:** `.github/workflows/release.yml` runs on push to `main` (after PR merge). It runs `pre-release-check` then tags `vYYYY.MM.DD-<shortsha>`.
- **Scheduled:** `weekly-matrix.yml` (shell syntax + bootstrap dry-run matrix), `deploy-smoke.yml` (smoke). Not PR gates.
- **Rule:** never add another workflow/job named `validate` that would make the required check ambiguous.

## 3. Branch & promotion flow

```
feature/*  ──PR + validate──▶  staging  ──PR + validate──▶  main
                                      ▲                        │
                                      └──── back-merge ────────┘
machine/<host> follows origin/<follow> by MERGE (default follow=main). Never merged wholesale into main.
```

- Tooling/docs/scripts/policy changes: `feature/*` (or `fix/*`/`docs/*`/`chore/*`) -> PR to `staging` -> test -> PR to `main` -> back-merge `main` -> `staging`.
- Machine-specific live config: capture on `machine/<host>` (policy-gated). Promote only by copying a specific reviewed file into a feature PR; never merge `machine/*` wholesale into `main`.
- Snapshot before risky work: tag `snapshot/<host>/YYYY-MM-DD[-HHMM]` on the machine branch tip.

## 3b. Branch-specific agent rules

Root `README.md` and `AGENTS.md` are **shared verbatim across branches** to prevent merge conflicts on `machine/<host>`. Put branch-only procedures in `docs/branches/main.md`, `docs/branches/staging.md`, or `hosts/<id>/RUNBOOK.md` (machine-only).

- **On `main`:** never push directly; only accept PRs from `staging` after required `validate`; cut release tags (`vYYYY.MM.DD-<shortsha>`); never merge `machine/*`; back-merge `main` into `staging` after promotions; roll back via revert PR (never force-push).
- **On `staging`:** required `validate` gate on every PR; use it to customize/configure/test tooling and features (canary `follow: staging` hosts); promote to `main` via PR, then accept back-merge from `main`; do not commit host-captured live config here.
- **On `machine/<host>`:** follow upstream by **merge** (never rebase after push); keep working tree clean before `dotctl sync` (dirty-tree guard aborts safely); view drift read-only, capture only via `dotctl capture` (allow-list + secret scan); never auto-stow over live `$HOME`; timer state lives in `hosts/<id>/host.yaml` and is captured under `hosts/*`; snapshot before risky work; never merge wholesale into `main`/`staging`; never edit shared tooling/policy here (use `feature/*` PRs).
- **On `feature|fix|docs|chore/*`:** one scoped concern, PR to `staging`, `validate` green, delete branch after merge.

## 4. Host config (single source of truth)

Per-host config: `hosts/<id>/host.yaml` (template: `hosts/_template/host.yaml`).

```yaml
id: <hostname>
platform: linux|windows
environment: native|wsl|vm|container
follow: main            # or staging (canary)
timers:
  pull:    { enabled: true,  schedule: hourly }   # auto pull+merge from origin/<follow>
  capture: { enabled: false, schedule: hourly }   # policy-gated capture; OFF by default
sync:
  auto_stow: false      # NEVER apply repo over live $HOME automatically
  push_on_capture: true
safety:
  protect_live_config: true
  require_secret_scan: true
  allowlisted_paths_only: true
```

## 5. Commands (safe defaults)

```bash
./scripts/dotctl status           # effective config/status (read-only)
./scripts/dotctl config           # show host config
./scripts/dotctl drift            # drift report (read-only, no git writes)
./scripts/dotctl sync             # fetch + merge origin/<follow> (no stow by default)
./scripts/dotctl capture          # policy-gated capture+push (machine branch only)
./scripts/dotctl apply            # explicit stow (ONLY when user asks)
./scripts/dotctl verify           # run validation
./scripts/dotctl timers status|apply|start|stop [pull|capture]
./scripts/bootstrap.sh --dry-run  # plan only
```

## 6. Hard rules (MUST / MUST NOT)

- **MUST NOT** commit secrets. `.gitignore` blocks them; `policy/secret-scan.sh` scans staged diffs.
- **MUST NOT** use `git add .` or unscoped `git add -u` in automation. Stage explicit allow-listed paths only.
- **MUST NOT** rebase a machine branch after it has been pushed. Merge only.
- **MUST NOT** overwrite/apply repo config over live `$HOME` unless the user explicitly asks (no auto-stow by default).
- **MUST NOT** merge `machine/*` wholesale into `main`/`staging`.
- **MUST NOT** create a second required CI check name `validate`.
- **MUST** keep `manifests/` at repo root (never under `packages/`).
- **MUST** keep hooks wired (`git config core.hooksPath .githooks`).
- **MUST** run `./scripts/validate.sh` before considering work done.
- **MUST** prefer `gh` for GitHub operations.

## 7. Formats (agents follow these)

- **Branches:** `main | staging | machine/<hostname> | feature/<slug> | fix/<slug> | docs/<slug> | chore/<slug>`
- **Commits:** `<type>: <short imperative>` where type is `feat|fix|docs|refactor|chore|test|ci` (optional scope rare). Examples: `feat: add host follow config`, `fix: handle missing staging ref`.
- **Auto-capture commits (machine only):** `auto(<host>): sync YYYY-MM-DD HH:MM`
- **PR title:** same style as commit. **PR body:** `## What` / `## Why` / `## Validation` / `## Risk/Rollback`.
- **Release tags (CI):** `vYYYY.MM.DD-<shortsha>`
- **Snapshot tags (manual):** `snapshot/<host>/YYYY-MM-DD[-HHMM]`
- **ADRs:** `docs/architecture/adr-NNN-<slug>.md` (Status/Context/Decision/Rationale/Alternatives).

## 8. Known gaps / current status

- GitHub rulesets are **active and verified** (repo `MBS-ORG/dotfiles`): `main-protect` (id `30618255`) and `staging-protect` (id `30618256`) require a PR + status check `validate`, and block force-push/deletion; `machine-protect` (id `30618258`) blocks force-push/deletion on `refs/heads/machine/*` while allowing direct fast-forward pushes. Repo setting `delete_branch_on_merge` is `false` so `machine/**` branches are never auto-deleted after PRs. Re-check via `gh api repos/MBS-ORG/dotfiles/rulesets` before relying on enforcement.
- `staging` is kept in sync with `main` via back-merge after promotions.
- Live machine configs are not auto-stowed into this repo; import is explicit/per-file.
- `dotctl timers` requires systemd user units installed (`scripts/install-timers.sh` or `bootstrap.sh --enable-timers`) and is opt-in; installed units target the actual clone path via `@REPO_ROOT@` substitution. Recommended live state: pull timer ON, capture timer OFF (manual reviewed capture).
- Historical/factory docs under `docs/archive/` and `docs/factory/` are not current policy; `README.md` and this file are canonical.
