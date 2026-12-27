# Branch Runbook — `staging` (Integration & Test Ring)

**Scope:** customize/configure/test tooling, scripts, policy, and docs before promoting to `main`. Canary hosts may set `follow: staging` in `hosts/<id>/host.yaml`.

## Rules
- Protected by active ruleset `staging-protect` (`30618256`): PR required, required status check `validate` (from `CI`), force-push and deletion blocked.
- Changes arrive via PR from `feature/*`, `fix/*`, `docs/*`, `chore/*` (or the one-time reviewed `machine/<host> -> staging` tooling promotion).
- Run `./scripts/validate.sh` locally before opening a PR; CI enforces `--ci --strict` with hooks wired.
- Do not commit host-captured live config here; captured config stays on `machine/<host>`.
- Accept back-merge PRs from `main` after every promotion to avoid divergence.

## Test & promote
1. Create a scoped branch from `staging`: `git switch -c feature/<slug> origin/staging`.
2. Implement, run `./scripts/validate.sh` and `tests/test_*.sh`, commit with `<type>: <short imperative>`, push, open PR to `staging` with `## What / ## Why / ## Validation / ## Risk/Rollback`.
3. `gh pr checks <n> --watch` -> `gh pr merge <n> --merge --delete-branch`.
4. Validate the integrated state on staging (and on a canary host if configured).
5. Open PR `staging -> main`, merge after `validate`, then merge back-merge PR `main -> staging`.

## Safe testing
- Never run `dotctl apply` / `stow.sh` against live `$HOME` unless explicitly requested; use `./scripts/bootstrap.sh --dry-run` and `stow -n` for dry checks.
- For E2E tests of sync/capture/timers, follow `hosts/<id>/RUNBOOK.md` on a machine branch.
