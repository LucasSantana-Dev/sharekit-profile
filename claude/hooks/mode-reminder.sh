#!/usr/bin/env bash
# UserPromptSubmit hook - combined caveman+ponytail+agent-econ+ADHD reminder (ADR-0050).
# Replaces caveman-mode.sh + ponytail-mode.sh: one ~125-token directive instead of
# ~600 tokens/turn. Full mode definitions: skills/caveman/SKILL.md, skills/i-have-adhd/SKILL.md
# and ADR-0050; this is the per-turn drift anchor. Toggle semantics:
#   "stop caveman" / "stop ponytail"  -> that mode off, THIS session only
#   "normal mode"                     -> caveman, ponytail and ADHD off, this session
#   "stop adhd..."                    -> ADHD off, only when the prompt STARTS with it
#   "caveman on|/caveman" / "ponytail on|/ponytail" -> back on
#   "adhd mode on" / "/i-have-adhd"   -> ADHD back on, only when the prompt STARTS with it
# The ADHD toggles are anchored on purpose: a substring match flips the mode whenever a
# prompt merely quotes the phrase (the older toggles still have that trap).
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0   # no jq -> degrade silently, never block the prompt
. "$(dirname "${BASH_SOURCE[0]}")/policy-mode.sh" 2>/dev/null || SHAREKIT_POLICY=default
[ "$SHAREKIT_POLICY" = operator ] || exit 0   # operator-policy hook (policy-mode.sh)
# Plugin copy steps aside when the user-level install already registers this hook, so the
# reminder is not injected twice per prompt (plugin and ~/.claude/settings.json both on).
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -f "${HOME:-}/.claude/hooks/mode-reminder.sh" ] \
  && grep -qs 'hooks/mode-reminder.sh' "${HOME:-}/.claude/settings.json"; then
  exit 0
fi

INPUT=$(cat)
PROMPT=$(printf '%s' "$INPUT" | jq -r '.prompt // empty' 2>/dev/null || true)
SID=$(printf '%s' "$INPUT" | jq -r '.session_id // "nosession"' 2>/dev/null || echo nosession)
CAVE_OFF="${TMPDIR:-/tmp}/.caveman-off-${SID}"
PONY_OFF="${TMPDIR:-/tmp}/.ponytail-off-${SID}"
ECON_OFF="${TMPDIR:-/tmp}/.agentecon-off-${SID}"
ADHD_OFF="${TMPDIR:-/tmp}/.adhd-off-${SID}"

LP=$(printf '%s' "$PROMPT" | tr '[:upper:]' '[:lower:]')
H="${LP:0:512}"   # strip leading blanks from a slice only: on bash 3.2 the strip is quadratic and a 100k blank prompt would hit the 5s hook timeout
LPS="${H#"${H%%[![:space:]]*}"}"   # prompt start, blanks removed: where the ADHD toggles match

case "$LPS" in
  "stop adhd"*)
    : > "$ADHD_OFF"
    jq -n '{"systemMessage":"ADHD mode OFF for this session."}'
    exit 0 ;;
esac
case "$LP" in
  *"normal mode"*)
    : > "$CAVE_OFF"; : > "$PONY_OFF"; : > "$ADHD_OFF"
    jq -n '{"systemMessage":"Caveman + Ponytail + ADHD OFF for this session. (Default back ON next session.)"}'
    exit 0 ;;
  *"stop caveman"*)
    : > "$CAVE_OFF"
    jq -n '{"systemMessage":"Caveman OFF for this session."}'
    exit 0 ;;
  *"stop ponytail"*)
    : > "$PONY_OFF"
    jq -n '{"systemMessage":"Ponytail OFF for this session."}'
    exit 0 ;;
esac
case "$LP" in *"caveman on"*|*"start caveman"*|*"/caveman"*) rm -f "$CAVE_OFF" ;; esac
case "$LPS" in "adhd mode on"*|"/i-have-adhd"*) rm -f "$ADHD_OFF" ;; esac
case "$LP" in *"ponytail on"*|*"start ponytail"*|*"/ponytail"*) rm -f "$PONY_OFF" ;; esac
case "$LP" in
  *"stop agent-econ"*|*"stop agent econ"*) : > "$ECON_OFF"; jq -n '{"systemMessage":"Agent-econ reminders OFF for this session."}'; exit 0 ;;
  *"agent-econ on"*|*"agent econ on"*) rm -f "$ECON_OFF" ;;
esac

D=""
[ ! -f "$CAVE_OFF" ] && D="Caveman: terse; code, errors, exact terms verbatim; plain prose for security, destructive, order-sensitive steps."
if [ ! -f "$PONY_OFF" ]; then
  [ -n "$D" ] && D="$D "
  D="${D}Ponytail: YAGNI, reuse, stdlib, minimal code; never trim validation, error handling or security."
fi
if [ ! -f "$ECON_OFF" ]; then
  [ -n "$D" ] && D="$D "
  D="${D}Agent-econ: recall first, grep-first briefs, reports <=200 lines."
fi
if [ ! -f "$ADHD_OFF" ]; then
  [ -n "$D" ] && D="$D "
  D="${D}ADHD (chat replies only, not code/commits/PRs/files/briefs): multi-step work leads with the next action, numbered steps max 5 with step N of M; verdict-first replies keep the verdict first; estimates only when grounded."
fi

[ -z "$D" ] && exit 0
jq -n --arg d "$D" \
  '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":$d}}'
exit 0
