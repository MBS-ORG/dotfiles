#!/usr/bin/env python3
"""Scan staged changes for secrets. Never prints matched values.

Only added lines from the staged diff (against HEAD) and staged file bytes are
inspected, so deleting a secret does not trigger a false positive.
"""
import re
import subprocess
import sys

PEM_KEY = "PRIVATE KEY"
PEM_RSA = "RSA " + PEM_KEY
PEM_OPENSSH = "OPENSSH " + PEM_KEY
PEM_EC = "EC " + PEM_KEY
PEM_DSA = "DSA " + PEM_KEY
PEM_PGP = "PGP " + PEM_KEY + " BLOCK"

PATTERNS = [
    ("AWS access key", re.compile(r"(?:AKIA|ASIA)[0-9A-Z]{16}")),
    ("GitHub PAT", re.compile(r"gh[pousr]_[0-9a-zA-Z]{36}")),
    ("GitHub fine-grained PAT", re.compile(r"github_pat_[0-9a-zA-Z]{22}_[0-9a-zA-Z]{59}")),
    ("OpenAI-style key", re.compile(r"sk-(?:proj-)?[A-Za-z0-9_-]{32,}")),
    ("Slack token", re.compile(r"xox[baprs]-[0-9a-zA-Z-]{10,}")),
    ("Slack webhook", re.compile(r"hooks\.slack\.com/services/[A-Za-z0-9/]+")),
    ("Discord webhook", re.compile(r"discord(?:app)?\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]{20,}")),
    ("JWT", re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}")),
    ("PEM private key", re.compile(r"-----BEGIN (?:[A-Z ]+ )?" + PEM_KEY + r"-----|BEGIN (?:[A-Z ]+ )?" + PEM_KEY)),
    ("PGP private key", re.compile(r"BEGIN " + PEM_PGP)),
    ("credential assignment", re.compile(
        r"(?i)\b(?:oauth_token|access_token|auth_token|api[_-]?key|client_secret|private_token)\b\s*[:=]\s*[\"']?[A-Za-z0-9_\-./+=]{24,}"
    )),
]


def git(*args):
    return subprocess.run(["git", *args], capture_output=True)


def scan_text(text, label):
    hits = []
    for name, pat in PATTERNS:
        for m in pat.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            hits.append(f"{label}:{line} | {name} [VALUE REDACTED]")
    return hits


def main():
    # Added lines only, no external diff drivers, force text for binary blobs.
    diff = git("diff", "--cached", "HEAD", "--unified=0", "--no-ext-diff", "--text")
    if diff.returncode != 0:
        # No HEAD yet (initial commit): fall back to staged-vs-empty tree.
        diff = git("diff", "--cached", "--unified=0", "--no-ext-diff", "--text")
    text = diff.stdout.decode("utf-8", "replace")
    added = []
    current_file = "(staged diff)"
    for line in text.splitlines():
        if line.startswith("+++ b/"):
            current_file = line[6:]
        elif line.startswith("+") and not line.startswith("+++"):
            added.append((current_file, line[1:]))

    hits = []
    for path, content in added:
        hits.extend(scan_text(content, path))

    # Also inspect raw staged bytes for binary blobs (PEM headers etc.).
    names = git("diff", "--cached", "HEAD", "--name-only", "--diff-filter=AM")
    if names.returncode != 0:
        names = git("diff", "--cached", "--name-only", "--diff-filter=AM")
    for raw in names.stdout.decode("utf-8", "replace").splitlines():
        blob = git("show", f":{raw}")
        if blob.returncode == 0 and b"\x00" in blob.stdout:
            hits.extend(scan_text(blob.stdout.decode("utf-8", "replace"), raw))

    # Unique hits, sorted
    for h in sorted(set(hits)):
        print("ERROR: secret pattern detected:", h, file=sys.stderr)
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
