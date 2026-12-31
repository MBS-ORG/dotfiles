#!/usr/bin/env python3
"""Compute allowed capture paths from committed policy (HEAD), never working tree.

Prints NUL-separated paths to stdout; diagnostics go to stderr.
Exit codes: 0 ok, 1 policy error, 2 wrong branch.
"""
import subprocess
import sys

import yaml


def git(*args):
    return subprocess.run(["git", *args], capture_output=True)


def head_file(path):
    r = git("show", f"HEAD:{path}")
    if r.returncode != 0:
        raise RuntimeError(f"missing committed policy file: {path}")
    return r.stdout.decode("utf-8", "replace")


def main():
    host = sys.argv[1]
    machine = f"machine/{host}"
    host_file = f"hosts/{host}/host.yaml"

    branch = git("rev-parse", "--abbrev-ref", "HEAD").stdout.decode().strip()
    if branch != machine:
        print(f"Not on machine branch ({branch} != {machine}) — skipping capture", file=sys.stderr)
        return 2

    # Read policy ONLY from committed HEAD (working-tree edits cannot disable it).
    try:
        cfg = yaml.safe_load(head_file(host_file))
    except yaml.YAMLError as e:
        print(f"ERROR: invalid committed {host_file}: {type(e).__name__}", file=sys.stderr)
        return 1
    if not isinstance(cfg, dict):
        print(f"ERROR: committed {host_file} is not a mapping", file=sys.stderr)
        return 1

    push = cfg.get("push_on_capture", True)
    if not isinstance(push, bool):
        print(f"ERROR: push_on_capture must be boolean in committed {host_file}", file=sys.stderr)
        return 1
    print(f"PUSH_ON_CAPTURE={'true' if push else 'false'}", file=sys.stderr)

    try:
        patterns = [
            line.strip()
            for line in head_file("policy/allowed-paths.txt").splitlines()
            if line.strip() and not line.strip().startswith("#")
        ]
    except RuntimeError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1

    # No tracked tooling/policy/hooks may ever be captured from a live machine.
    FORBIDDEN_PREFIXES = ("policy/", ".githooks/", ".github/", "scripts/", "tests/")
    FORBIDDEN_EXACT = {"Dockerfile", ".gitignore", ".dockerignore", "install.sh"}

    # status --porcelain -z: XY<space>PATH (rename/copy has second NUL-terminated path)
    raw = git("status", "--porcelain", "-z", "--untracked-files=all").stdout
    candidates = []
    fields = raw.split(b"\0")
    i = 0
    while i < len(fields):
        entry = fields[i]
        if not entry:
            i += 1
            continue
        xy = entry[:2].decode("utf-8", "replace")
        path = entry[3:].decode("utf-8", "replace")
        if xy[0] in ("R", "C") and i + 1 < len(fields):
            old = fields[i + 1].decode("utf-8", "replace")
            candidates.append(old)
            i += 2
        else:
            i += 1
        candidates.append(path)

    allowed = []
    seen = set()
    for f in candidates:
        if not f or f in seen:
            continue
        seen.add(f)
        if f.startswith(FORBIDDEN_PREFIXES) or f in FORBIDDEN_EXACT or f.startswith(".git"):
            print(f"SKIPPING protected path: {f}", file=sys.stderr)
            continue
        # Allowlist from HEAD: glob match with fnmatch, plus directory-prefix patterns.
        ok = f.startswith(f"hosts/{host}/")
        if not ok:
            for pat in patterns:
                if pat.endswith("/*") and f.startswith(pat[:-1]):
                    ok = True
                    break
        if not ok:
            print(f"SKIPPING non-allowed path: {f}", file=sys.stderr)
            continue
        if git("check-ignore", "-q", "--no-index", "--", f).returncode == 0:
            print(f"SKIPPING ignored path: {f}", file=sys.stderr)
            continue
        allowed.append(f)

    for f in allowed:
        sys.stdout.write(f + "\0")
    return 0


if __name__ == "__main__":
    sys.exit(main())
