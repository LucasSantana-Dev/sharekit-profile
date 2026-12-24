#!/usr/bin/env bash
# SessionStart hook: after /virar-sessao clears a session, resume its handoff by itself.
# Speaks only when `handoffs virar` marked this app session. Without a mark it exits before
# Python starts, so nobody else pays for it or sees their open handoffs listed.
# No matcher on purpose: only startup and clear resume; any other source drops the mark, so a
# session that was resumed instead of cleared does not fire a late /retomar.
# No policy gate either: the mark is the user's own request.
set -uo pipefail

[ -f "${HOME:-}/.claude/handoffs/.retomar/${CLAUDE_CODE_HOST_SESSION_ID:-}" ] || exit 0

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HANDOFFS="$ROOT/skills/handoff/bin/handoffs"
[ -f "$HANDOFFS" ] || exit 0   # hooks installed without the skills
. "$ROOT/hooks/py-resolve.sh" 2>/dev/null || PY=""
[ -n "${PY:-}" ] || exit 0
"$PY" "$HANDOFFS" hook --so-marca || exit 0
