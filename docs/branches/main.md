# Branch Runbook — `main` (Production / Desired State)

**Scope:** production baseline, release tags, and the source machines follow by default (`follow: main`).

## Rules
- Protected by active ruleset `main-protect` (`30618255`): PR required, required status check `validate` (from `CI`), force-push and deletion blocked.
- Only accept PRs from `staging` (never direct pushes, never wholesale merges of `machine/*`).
- Back-merge `main` into `staging` immediately after every promotion (PR `main -> staging`, `validate` required).
- Promote reviewed, individual machine config files only via a `feature/*` PR — never merge a machine branch wholesale.
- Never edit host-specific `hosts/<host>/host.yaml` or capture live `$HOME` state here.

## Promote staging -> main
1. `gh pr view` on `staging -> main` (or `gh pr create --base main --head staging`); body uses `## What / ## Why / ## Validation / ## Risk/Rollback`.
2. Wait for `validate` green: `gh pr checks <n> --watch`.
3. Merge with a merge commit: `gh pr merge <n> --merge` (head branch is preserved; `delete_branch_on_merge=false`).
4. Back-merge via PR `main -> staging`, then verify `gh api repos/MBS-ORG/dotfiles/compare/main...staging --jq '{ahead_by,behind_by}'`.

## Releases
- Push to `main` triggers `.github/workflows/release.yml`: `pre-release-check` then tag `vYYYY.MM.DD-<shortsha>`.
- Snapshot tags use `snapshot/<host>/YYYY-MM-DD[-HHMM]` and belong on machine branches, not `main`.

## Rollback
- Revert the offending merge commit via a new PR (`git revert -m 1 <merge-sha>`) -> `staging` -> `main`, or revert directly with PR + `validate`. Never force-push or delete tags.
- Verify branch protection with `gh api repos/MBS-ORG/dotfiles/rulesets`.
