#!/usr/bin/env bash
# SessionStart hook: loads the full i-have-adhd rules into context once per session (and
# again after /clear or a compaction), so ADHD output shaping is on by default, not only
# the one-line mode-reminder anchor. Operator-policy hook (policy-mode.sh).
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0
. "$(dirname "${BASH_SOURCE[0]}")/policy-mode.sh" 2>/dev/null || SHAREKIT_POLICY=default
[ "$SHAREKIT_POLICY" = operator ] || exit 0
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && grep -qs 'hooks/adhd-session-start.sh' "${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/settings.json"; then
  exit 0   # user-level install already runs it; do not inject the rules twice
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$ROOT/skills/i-have-adhd/SKILL.md"
[ -f "$SKILL" ] || exit 0

BODY=$(awk 'NR==1 && /^---$/ {fm=1; next} fm && /^---$/ {fm=0; next} !fm' "$SKILL")
[ -n "$BODY" ] || exit 0
jq -n --arg d "ADHD mode is ON by default for this session (skill i-have-adhd, already loaded below; do not invoke it again).
$BODY" '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":$d}}'
