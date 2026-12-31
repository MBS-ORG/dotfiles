#!/usr/bin/env bash
# Scan staged diff (added lines only) for secrets. Never prints matched values.
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 policy/secret-scan.py "$@"
