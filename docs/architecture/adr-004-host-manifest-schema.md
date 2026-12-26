# ADR-004: Host Manifest Schema

Date: 2026-10-24

## Status
Accepted

## Context
Need a way to determine what config applies to a host without branch names determining configuration.

## Decision
Each host has `hosts/<id>/host.yaml` with:
- `id`: unique host identifier
- `platform`: `linux` | `windows`
- `environment`: `native` | `wsl` | `vm` | `container`
- `profile`: list of profile names
- `modules`: list of modules to enable

Branch names control when/how changes move, not what config applies. The host manifest does that.

## Rationale
Decouples deployment workflow from configuration selection.

## Alternatives Considered
- Branch-based config: couples workflow and config (anti-pattern)
- Environment variables only: not declarative/versionable
