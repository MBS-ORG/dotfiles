# ADR-003: Security Model

Date: 2026-10-24

## Status
Accepted

## Context
Need defense in depth for secrets and branch protection.

## Decision
- Enforcement is server-side (branch protection rulesets). Client hooks are convenience only.
- Hooks present but not wired (`core.hooksPath` unset) create false confidence — always wire them.
- Machine→Git is opt-in and reviewed: allow-list + secret scan, never blanket `git add .` or `git add -u`
- Secrets blocked by .gitignore patterns and secret-scan on staged diffs

## Rationale
Server-side enforcement survives `--no-verify` and local hook deletion.

## Alternatives Considered
- Client-only enforcement: easily bypassed
- Trust developers: insufficient
