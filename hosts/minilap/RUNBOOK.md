# Host Runbook — `minilap` (`machine/minilap`)

**Purpose:** per-host live-state sync, drift view, policy-gated capture, and snapshot/rollback anchor for this machine.  
**Upstream follow:** `main` (configurable in `hosts/minilap/host.yaml`; `staging` for canary).  
**Canonical shared docs:** root `README.md` and `AGENTS.md` (identical across branches). This runbook is machine-only and is never merged wholesale into `main`/`staging`.

## Branch rules
- Merge `origin/<follow>` into `machine/minilap` via `./scripts/dotctl sync` — **never rebase** after push.
- `machine-protect` ruleset blocks force-push/deletion; fast-forward push allowed.
- Dirty tracked tree aborts `dotctl sync` safely (no force checkout). Resolve or capture first.
- No auto-stow (`sync.auto_stow: false`): repo configs are **never** applied over live `$HOME` unless you explicitly run `./scripts/dotctl apply`.
- Capture only allow-listed paths (`policy/allowed-paths.txt`: `packages/*`, `manifests/*`, `hosts/*`) with `policy/secret-scan.sh` enforced. No `git add .` / unscoped `git add -u`.
- Snapshot before risky work: `git tag snapshot/minilap/YYYY-MM-DD[-HHMM] && git push origin <tag>`.
- Promote an individual reviewed config file to `main` only by copying it into a `feature/*` PR; never merge `machine/minilap` wholesale.

## Timers (recommended live state: pull ON, capture OFF)
```bash
./scripts/install-timers.sh                 # installs units with @REPO_ROOT@ -> this clone path
./scripts/dotctl timers status              # config flags + systemd enablement
./scripts/dotctl timers start pull          # sets host.yaml pull.enabled=true + enables dotfiles-pull.timer
./scripts/dotctl timers stop capture        # keeps capture OFF (manual reviewed capture)
./scripts/dotctl timers apply               # applies both flags from host.yaml
```
- `dotfiles-pull.timer` (hourly, persistent): fetch + merge `origin/<follow>` into `machine/minilap`, no stow, then validate.
- `dotfiles-capture.timer` (hourly, **OFF by default**): policy-gated capture would commit+push allow-listed changes; enable only if you explicitly want automatic capture.
- Timer state is stored in `hosts/minilap/host.yaml` (allow-listed); toggles show as repo drift until captured.

## Live state view / diff / capture
```bash
./scripts/dotctl status                     # effective host config/status (read-only)
./scripts/dotctl config                     # show host.yaml
./scripts/dotctl drift                      # local repo drift (read-only)
./scripts/dotctl diff                       # diff summary (read-only)
./scripts/dotctl verify                     # full validation
./scripts/dotctl capture                    # policy-gated commit ("auto(minilap): sync ...") + push
./scripts/dotctl sync                       # merge origin/<follow> (no stow)
```
To sync live `$HOME` config: inspect differences against `packages/<pkg>/` first, then import selected files per-file (never blanket copy). Commit via `dotctl capture` so secret scan and allow-list run.

## E2E checklist (live-safe; no stow over `$HOME`)
1. Preconditions: `git config core.hooksPath` = `.githooks`; `./scripts/validate.sh` PASS; `gh api repos/MBS-ORG/dotfiles/rulesets` active; `./scripts/dotctl status`; snapshot tag created.
2. Read-only: `dotctl drift`, `dotctl diff`, `dotctl config`, `dotctl verify`.
3. Install + pull timer: `install-timers.sh` -> `tests/test_timer_units.sh` PASS -> `dotctl timers start pull` -> `systemctl --user list-timers dotfiles-pull.timer` -> `systemctl --user start dotfiles-pull.service` -> `journalctl --user -u dotfiles-pull.service --no-pager -n 30` -> verify merge-only, no stow, validate PASS.
4. Capture policy (harmless additive files only):
   - allow-listed file -> `auto(minilap): sync YYYY-MM-DD HH:MM` commit + push;
   - seeded fake PEM key -> `policy/secret-scan.sh` blocks and unstages;
   - non-allowed path (e.g. `.github/`) -> skipped;
   - dirty tracked tree -> `dotctl sync` exits with guard message, no force checkout.
5. Confirm capture timer remains disabled; optional live config import is explicit/per-file after review.

## Rollback
- Stop timers: `./scripts/dotctl timers stop pull` (and `capture` if enabled).
- Restore a file from snapshot: `git checkout snapshot/minilap/<tag> -- <path>` then commit via `dotctl capture`.
- Restore repo state via `git revert <commit>` (merge commits need `-m 1`), then push fast-forward. Never force-push or delete snapshot tags.
