# ADR-006: Staged Chezmoi Migration Toward a Single `main` Branch

Date: 2026-12-31

## Status
Proposed

## Context
The current stow + `machine/<host>` branch model requires per-host branches, an auto-capture script with a policy engine, and a pull/merge service to keep host branches current. Audit verification confirmed that this sync machinery is fragile (auto-stow via `post-merge`, allowlist/secret-scan bypasses, index destruction, pull races, silent validation failures). Chezmoi replaces the sync/capture machinery with a declaration of desired state in a single source tree, explicit `chezmoi apply`, and `chezmoi diff` for drift. A small trial (`git`, `starship`, `zsh`) succeeded in a temporary `$HOME` with `chezmoi v2.75.0`.

## Decision
- Land the security baseline for the existing stow model first (PR #29 / C1–C6 fixes) before changing the state model.
- Prepare (but do not apply to live `$HOME`) a staged migration to chezmoi with a single `main` branch:
  - `~/.local/share/chezmoi` is the desired-state source, containing `dot_*` entries and `.chezmoiignore`.
  - Per-host differences are templates/data (`chezmoi.toml.tmpl`, `.chezmoiignore`), not long-lived machine branches.
  - Secrets are never stored in chezmoi source: `.chezmoiignore` plus the existing secret scan / pre-commit hook remain mandatory.
  - Pull (`git pull --ff-only`) updates the source; `chezmoi apply` is always explicit and reviewed, never timer-driven.
- Keep `machine/*` branches, direct-push capture, and `pull.timer` operational **until** the migration PR is accepted and the host is migrated with a verified rollback path. Do not add PR-required rulesets to `machine/*` while direct-push capture exists.

## Rationale
Removes the capture/pull state machine and its failure modes while keeping strong security boundaries (no secrets in Git, no auto-stow over live `$HOME`). Staging the migration avoids a big-bang cutover on a working desktop.

## Alternatives Considered
- Single `main` branch with stow and per-host overlays: still needs custom drift/capture tooling.
- Big-bang chezmoi cutover: high risk to live `$HOME` with no incremental validation.
- Requiring PRs on `machine/*` immediately: breaks direct-push capture until a replacement exists.
