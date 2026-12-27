# ADR-002: State Model

Date: 2026-10-24

## Status
Accepted

## Context
Need to avoid conflating different kinds of state.

## Decision
Three kinds of state, never conflated:
1. Desired state lives in `main`/`staging` (committed)
2. Runtime state (caches, logs, package-manager state) lives only on the machine and is never committed
3. Observed state is what reconciliation sees on disk — compared against desired state, never a commit target

## Rationale
Prevents accidental commits of ephemeral/runtime data and maintains clear separation of concerns.

## Alternatives Considered
- Commit everything: leads to machine-specific pollution
- Only track configs: too vague without explicit categories
