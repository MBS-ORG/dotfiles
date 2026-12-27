# ADR-005: Host Config and Opt-in Timers

Date: 2026-12-27

## Status
Accepted

## Context
Machines need a safe way to auto-pull upstream changes and (optionally) capture local changes, without hardcoding behavior or risking live config.

## Decision
- Single per-host config: `hosts/<id>/host.yaml` (template `_template/host.yaml`).
- `follow` controls upstream source (`main` default, `staging` for canary).
- `timers.pull.enabled` defaults true (auto pull+merge by merge, no rebase); `timers.capture.enabled` defaults false.
- `sync.auto_stow` defaults false to protect live `$HOME` config.
- Capture is policy-gated (allow-list + secret scan) even when timer-enabled.
- Systemd user units are installed only via explicit opt-in; enable/disable controlled via `dotctl timers`.

## Rationale
One obvious config file, safe defaults, explicit opt-in for risky/automatic capture.

## Alternatives Considered
- Separate config file: more drift.
- Always-on auto-capture: conflicts with "explicit reviewed capture" safety model.
- Rebase-based sync: unsafe for pushed machine branches.
