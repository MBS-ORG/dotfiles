# AGENT.md — Dotfiles Repo Agent Guide

This file orients any AI agent working in `MBS-ORG/dotfiles`. It does not replace `README.md` — it tells you which doc to trust for which question, and states the guardrails.

**Repo:** https://github.com/MBS-ORG/dotfiles  
**Branch protection:** Rulesets applied to `main`, `staging`, and `machine/**` (server-side enforcement). Direct pushes to `main` are rejected.  
**Last updated:** 2026-10-24

## 1. What this repo is

A Stow-managed, multi-machine dotfiles platform with a GitOps branch hierarchy. Three kinds of state are never conflated: desired state (main/staging), runtime state (machine-only), observed state (disk, never committed). Branches control when/how changes move; host manifests determine what config applies.

## 2. Document map

| You're asking... | Read this |
|---|---|
| "How do I run/build/validate this today?" | `README.md` + this file |
| "Why is it designed this way?" | `docs/architecture/` (ADRs) |
| "Historical design discussion" | `docs/src/` (provenance only, not current status) |

## 3. Repository tree (verified)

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
├── .githooks/           # pre-commit, post-merge (wired via core.hooksPath)
├── state/               # gitignored — local reconciler cache
├── .gitignore
├── .stow-local-ignore
└── README.md
```

## 4. Commands that work

```bash
./scripts/dotctl status           # show status
./scripts/dotctl drift            # show drift without touching git
./scripts/bootstrap.sh --dry-run  # dry run bootstrap
./scripts/stow.sh                 # stow all packages
./scripts/validate.sh             # full validation
./scripts/pull-updates.sh         # merge-based sync from staging
./scripts/push-changes.sh         # policy-gated push (machine branch only)
```

## 5. Branching

```
feature/*  ──PR + required check──▶  staging  ──PR + required check──▶  main
machine/<host>  (direct push, allow-listed paths; merge from base, never rebase after push)
```

## 6. Known gaps

- Some workflows may need consolidation for single required check name
- Full CI/CD matrix setup in progress per Phase 5
- Host manifests created per machine as needed

## 7. Guardrails

- **manifests/ is never nested inside packages/** — tested
- **No automated commit uses `git add .` or unscoped `git add -u`** — allow-list + secret scan enforced
- **Machine branches are merged, never rebased once pushed**
- **A hook file existing is not the same as hook running** — always verify `core.hooksPath`
- **Exactly one CI job name is "required" per protected branch**
- **Never commit secrets** — .gitignore blocks patterns, secret-scan enforces
- **Run `./scripts/validate.sh` before considering changes done**
