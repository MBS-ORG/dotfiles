#!/usr/bin/env bash
# CI-safe test: run the hermetic chezmoi trial if a binary is available.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if ! command -v chezmoi >/dev/null 2>&1 && [[ -z "${CHEZMOI_BIN:-}" ]]; then
  echo "SKIP: chezmoi not installed"
  exit 0
fi
bash "$ROOT/scripts/chezmoi-trial.sh"
