#!/usr/bin/env bash
# Scan staged diff for secrets.
# Note: the PEM header constants are split so this file's own source does not
# contain a literal match for its patterns (avoids false self-positives).
set -euo pipefail

PEM_KEY="PRIVATE KEY"
PEM_RSA="RSA PRIVATE KEY"
PEM_OPENSSH="OPENSSH PRIVATE KEY"
PEM_EC="EC PRIVATE KEY"
PEM_DSA="DSA PRIVATE KEY"
PEM_PGP="PGP PRIVATE KEY BLOCK"

# Patterns that indicate secrets
PATTERNS=(
  "BEGIN ${PEM_KEY}"
  "BEGIN ${PEM_RSA}"
  "BEGIN ${PEM_OPENSSH}"
  "BEGIN ${PEM_EC}"
  "BEGIN ${PEM_DSA}"
  "BEGIN ${PEM_PGP}"
  'AKIA[0-9A-Z]{16}'
  'ghp_[0-9a-zA-Z]{36}'
  'gho_[0-9a-zA-Z]{36}'
  'github_pat_[0-9a-zA-Z]{22}_[0-9a-zA-Z]{59}'
  'sk-[a-zA-Z0-9]{48}'
  'xox[baprs]-[0-9a-zA-Z-]+'
)

# Get staged diff
DIFF=$(git diff --cached)

for pattern in "${PATTERNS[@]}"; do
  if printf '%s\n' "$DIFF" | grep -qE "$pattern"; then
    echo "ERROR: Secret pattern detected: ${pattern}" >&2
    exit 1
  fi
done

exit 0
