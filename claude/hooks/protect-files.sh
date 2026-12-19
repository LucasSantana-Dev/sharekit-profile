#!/usr/bin/env bash
set -euo pipefail
INPUT=$(cat)
if command -v jq >/dev/null 2>&1; then
  FILE_PATH=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty' 2>/dev/null || true)
else
  # No jq (stock macOS <= 14, many Windows setups): read the one string field with sed so
  # the guard still blocks instead of silently allowing every write. Escaped quotes and
  # backslashes survive as-is; the backslash normalization below handles Windows paths.
  FILE_PATH=$(printf '%s' "$INPUT" | tr '\n' ' ' \
    | sed -nE 's/.*"file_path"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' | head -n 1)
fi
[ -z "$FILE_PATH" ] && exit 0
# Windows sends backslash paths: normalize so every pattern below matches.
FILE_PATH=$(printf '%s' "$FILE_PATH" | tr '\134' '/')
block() { echo "BLOCKED: $1" >&2; exit 2; }
# Allowlist: template/placeholder files are committed examples with no real
# secrets (gitleaks still scans them). Exempt them BEFORE the protective case so
# .env.example / .env.sample stay editable, while real .env, .env.local,
# .env.production, and key/cert files below remain blocked.
case "$FILE_PATH" in
  *.example|*.sample|*.template|*.dist) exit 0 ;;
esac
case "$FILE_PATH" in
  *"/.env"|*"/.env."*|*"/.credentials.json"|*"/credentials.json"|*"/.git/"*|*"/.ssh/"*|*"/.aws/"*|*"/.gcloud/"*|*"/.npmrc"|*"/id_rsa"|*"/id_ed25519"|*.pem|*.key|*.p12|*.pfx) block "$FILE_PATH is protected or secret-bearing" ;;
esac
# secret-store's allowlist and audit log: only the owner edits them (2026-12-13).
case "$(printf '%s' "$FILE_PATH" | tr 'A-Z' 'a-z')" in
  *"/.config/secret-store/"*) block "$FILE_PATH is secret-store state (allowlist / audit log); the owner edits it by hand" ;;
esac
# Session transcripts and agent memory live in sqlite (claude-mem.db and friends).
# A write there is either corruption or exfiltration, and the -wal/-shm siblings
# carry the same content (2026-08-28).
case "$FILE_PATH" in
  *.db|*.db-wal|*.db-shm|*.sqlite|*.sqlite3|*.sqlite-wal|*.sqlite-shm) block "$FILE_PATH is a database store (session transcripts / secrets at rest)" ;;
esac
exit 0
