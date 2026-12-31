# Staged Chezmoi Migration (Proposal — not applied)

This document is the reviewable plan for ADR-006. **Nothing here modifies live `$HOME`.**

## Why
Chezmoi removes the auto-capture / auto-stow sync machinery that caused the verified C1–C6 findings, replacing it with a declarative source tree, explicit `chezmoi diff`, and explicit `chezmoi apply`.

## What this PR adds
- `docs/architecture/adr-006-chezmoi-single-main-migration.md` — decision record (Status: Proposed).
- `.chezmoiignore` — secrets and machine-local paths that must never enter chezmoi source.
- `scripts/chezmoi-trial.sh` — hermetic trial in a temporary `$HOME` (`git`, `starship`, `zsh`).
- `tests/test_chezmoi_trial.sh` — CI-safe test (skips cleanly if `chezmoi` is absent).

## Preconditions before any host migration
1. Security baseline PR (C1–C6 fixes) merged and `validate` green.
2. `gitleaks` or `policy/secret-scan.py` + pre-commit secret scan active on the new source tree.
3. Snapshot tag on current branch (`snapshot/<host>/YYYY-MM-DD`) and a copy of live config.
4. `chezmoi` installed (`omarchy install chezmoi` or official release binary), **not** a system-wide untrusted script.

## Trial (no effect on real config)
```bash
CHEZMOI_BIN=$(command -v chezmoi) scripts/chezmoi-trial.sh
```
The trial seeds three files in a temp `$HOME`, converts them to chezmoi source (`dot_*`), runs `chezmoi diff`, `chezmoi apply --dry-run`, simulates drift, restores with `chezmoi apply --force`, and prints a rollback command that only deletes temp dirs. Verified with `chezmoi v2.75.0`.

## Cutover sequence for one host (manual, reviewed)
1. `git pull --ff-only` on `main`; `dotctl timers stop pull` during cutover.
2. `chezmoi init --source ~/.local/share/chezmoi`; import with `chezmoi add` one file at a time, running `chezmoi diff` and the secret scan after each batch.
3. `chezmoi apply --dry-run` then `chezmoi apply --verbose`; verify apps still work.
4. Rollback: stop using chezmoi, restore files from the rescue backup, re-enable the stow baseline (`git checkout machine/<host>` on the pre-cutover tag and `scripts/stow.sh`), then re-enable `dotfiles-pull.timer`.
5. Only after the host is stable: stop direct-push capture for that host and retire its `machine/<host>` branch. Do **not** add PR-required rulesets to `machine/*` before this step.

## Security boundaries
- No `chezmoi apply` from timers or hooks; always explicit and reviewed.
- Secrets stay in the system keyring (`gh auth` uses libsecret here); `.chezmoiignore` plus secret scanning prevent accidental capture.
- Single `main` branch means host-specific data lives in templates/ignored files, not divergent branches.
