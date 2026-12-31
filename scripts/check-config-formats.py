#!/usr/bin/env python3
"""Validate JSON, JSONC, TOML and YAML config files in the repository.

Prints one line per invalid file and exits 1 if any file fails to parse.
Also fails if a required parser is unavailable (no silent skips).
"""
import glob
import json
import re
import sys

try:
    import tomllib
except ImportError:
    try:
        import tomli as tomllib
    except ImportError:
        tomllib = None

try:
    import yaml
except ImportError:
    yaml = None

bad = []
checked = 0


def check(path, parser):
    global checked
    checked += 1
    try:
        parser(path)
    except Exception as exc:
        bad.append(f"{path}: {type(exc).__name__}: {exc}")


def parse_jsonc(path):
    with open(path, encoding="utf-8") as fh:
        raw = fh.read()
    # Remove // comments outside URLs; good enough for our JSONC configs.
    stripped = re.sub(r"(?<!:)//.*", "", raw)
    json.loads(stripped)


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--file":
        path = sys.argv[2]
        if path.endswith(".json"):
            check(path, lambda p: json.load(open(p, encoding="utf-8")))
        elif path.endswith(".jsonc"):
            check(path, parse_jsonc)
        elif path.endswith(".toml"):
            if tomllib is None:
                bad.append("No Python TOML parser available (need Python 3.11+ or tomli)")
            else:
                check(path, lambda p: tomllib.load(open(p, "rb")))
        elif path.endswith((".yaml", ".yml")):
            if yaml is None:
                bad.append("PyYAML unavailable (install python3-yaml)")
            else:
                check(path, lambda p: yaml.safe_load(open(p, encoding="utf-8")))
        else:
            print("Unsupported config extension:", path, file=sys.stderr)
            return 1
        for line in bad:
            print("INVALID:", line, file=sys.stderr)
        return 1 if bad else 0

    for f in sorted(glob.glob("packages/**/*.json", recursive=True)):
        check(f, lambda p: json.load(open(p, encoding="utf-8")))
    for f in sorted(glob.glob("packages/**/*.jsonc", recursive=True)):
        check(f, parse_jsonc)
    toml_files = sorted(glob.glob("packages/**/*.toml", recursive=True))
    if toml_files:
        if tomllib is None:
            bad.append("No Python TOML parser available (need Python 3.11+ or tomli)")
        else:
            for f in toml_files:
                check(f, lambda p: tomllib.load(open(p, "rb")))
    yaml_files = sorted(
        glob.glob("hosts/**/*.yaml", recursive=True)
        + glob.glob("hosts/**/*.yml", recursive=True)
        + glob.glob(".github/workflows/*.yaml", recursive=True)
        + glob.glob(".github/workflows/*.yml", recursive=True)
    )
    if yaml_files:
        if yaml is None:
            bad.append("PyYAML unavailable (install python3-yaml)")
        else:
            for f in yaml_files:
                check(f, lambda p: yaml.safe_load(open(p, encoding="utf-8")))

    if bad:
        for line in bad:
            print("INVALID:", line, file=sys.stderr)
        return 1
    print(f"OK: {checked} config file(s) parsed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
