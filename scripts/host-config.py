#!/usr/bin/env python3
"""Read host.yaml with a real YAML parser and fail closed on malformed config.

Usage: host-config.py [--host <id>] <key>
Keys: id, platform, environment, follow, pull.enabled, pull.schedule,
      capture.enabled, capture.schedule, auto_stow, push_on_capture,
      protect_live_config, require_secret_scan, allowlisted_paths_only,
      packages, all (JSON)
"""
import argparse
import json
import os
import re
import sys

try:
    import yaml
except ImportError:
    sys.exit("ERROR: PyYAML is required to parse host.yaml")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULTS = {
    "id": None,
    "platform": "linux",
    "environment": "native",
    "follow": "main",
    "pull.enabled": True,
    "pull.schedule": "hourly",
    "capture.enabled": False,
    "capture.schedule": "hourly",
    "auto_stow": False,
    "push_on_capture": True,
    "protect_live_config": True,
    "require_secret_scan": True,
    "allowlisted_paths_only": True,
    "packages": [],
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default=None)
    ap.add_argument("key")
    args = ap.parse_args()

    host = args.host or os.uname().nodename.split(".")[0].lower()
    path = os.path.join(ROOT, "hosts", host, "host.yaml")
    cfg = dict(DEFAULTS)
    cfg["id"] = host

    if os.path.isfile(path):
        try:
            with open(path, encoding="utf-8") as fh:
                data = yaml.safe_load(fh)
        except yaml.YAMLError as exc:
            sys.exit(f"ERROR: invalid YAML in {path}: {type(exc).__name__}")
        if data is None:
            data = {}
        if not isinstance(data, dict):
            sys.exit(f"ERROR: {path} must be a YAML mapping")

        def section(name):
            val = data.get(name, {})
            if val is None:
                return {}
            if not isinstance(val, dict):
                sys.exit(f"ERROR: '{name}' in {path} must be a mapping")
            return val

        timers = section("timers")
        pull = section("pull") if not isinstance(timers.get("pull"), bool) else {}
        capture = section("capture") if not isinstance(timers.get("capture"), bool) else {}
        sync = section("sync")
        safety = section("safety")

        for key, val in (
            ("id", data.get("id")),
            ("platform", data.get("platform")),
            ("environment", data.get("environment")),
            ("follow", data.get("follow")),
            ("auto_stow", sync.get("auto_stow")),
            ("push_on_capture", sync.get("push_on_capture")),
            ("protect_live_config", safety.get("protect_live_config")),
            ("require_secret_scan", safety.get("require_secret_scan")),
            ("allowlisted_paths_only", safety.get("allowlisted_paths_only")),
            ("packages", data.get("packages")),
        ):
            if val is not None:
                cfg[key] = val
        if "pull" in timers and isinstance(timers["pull"], dict):
            for sub in ("enabled", "schedule"):
                if timers["pull"].get(sub) is not None:
                    cfg[f"pull.{sub}"] = timers["pull"][sub]
        if "capture" in timers and isinstance(timers["capture"], dict):
            for sub in ("enabled", "schedule"):
                if timers["capture"].get(sub) is not None:
                    cfg[f"capture.{sub}"] = timers["capture"][sub]

    for key in ("follow", "platform", "environment"):
        if not isinstance(cfg[key], str) or not re.fullmatch(r"[a-zA-Z0-9_.-]+", cfg[key]):
            sys.exit(f"ERROR: invalid {key} in {path}")
    for key in (
        "pull.enabled", "capture.enabled", "auto_stow", "push_on_capture",
        "protect_live_config", "require_secret_scan", "allowlisted_paths_only",
    ):
        if not isinstance(cfg[key], bool):
            sys.exit(f"ERROR: {key} in {path} must be a boolean")
    if not isinstance(cfg["packages"], list) or not all(isinstance(p, str) for p in cfg["packages"]):
        sys.exit(f"ERROR: packages in {path} must be a list of strings")

    if args.key == "all":
        print(json.dumps(cfg, sort_keys=True))
    elif args.key in cfg:
        val = cfg[args.key]
        print("true" if val is True else "false" if val is False else "\n".join(val) if isinstance(val, list) else val)
    else:
        sys.exit(f"ERROR: unknown key '{args.key}'")


if __name__ == "__main__":
    main()
