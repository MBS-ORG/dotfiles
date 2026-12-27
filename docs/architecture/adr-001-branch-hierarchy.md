# ADR-001: Branch Hierarchy

Date: 2026-10-24

## Status
Accepted

## Context
We need a clear promotion path for dotfiles changes across environments with safety controls.

## Decision
Adopt a 3-tier branch hierarchy:
- `feature/*` — short-lived, PR + required check to `staging`
- `staging` — integration/canary ring, PR + required check to `main`
- `main` — production, tags cut here
- `machine/<host>` — per-machine branches, direct push allowed with allow-list; merged from base (never rebased after push)

## Rationale
Separates integration testing from production, allows per-machine customization without blocking promotion, and enforces review gates at promotion boundaries.

## Alternatives Considered
- Single branch (main only): simpler but no integration gate
- Trunk-based only: insufficient for per-machine state management
