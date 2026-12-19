#!/usr/bin/env bash
# policy-mode.sh: sourced by hooks. Sets SHAREKIT_POLICY to "operator" or "default".
#
# Universal guards (secret reads, protected files, force-push or deletion of main/release,
# automation on another person's PR) run in both modes. The operator policy adds the
# profile author's personal rules on top: no AI-attribution trailers, PR-only pushes to
# main/release, fail-closed PR checks when gh cannot answer, env-dump blocks, the stuck-loop
# and session-length guards and the caveman/ponytail reminders.
#
# Resolution, first match wins:
#   1. SHAREKIT_OPERATOR_POLICY=on|off (env; settings.json "env" or the shell)
#   2. the plugin option operator_policy=on|off (exported as CLAUDE_PLUGIN_OPTION_OPERATOR_POLICY)
#   3. auto: "operator" when ~/.claude/CLAUDE.md is this profile's operator file (its
#      "# Agent-OS Core" heading), i.e. the user installed these rules and the hooks
#      enforce what they adopted; "default" otherwise.
#   . "$(dirname "${BASH_SOURCE[0]}")/policy-mode.sh" 2>/dev/null || SHAREKIT_POLICY=default
_sk_policy_value() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    on|1|true|yes|operator) echo operator ;;
    off|0|false|no|default) echo default ;;
    *) echo "" ;;
  esac
}
SHAREKIT_POLICY="$(_sk_policy_value "${SHAREKIT_OPERATOR_POLICY:-}")"
[ -n "$SHAREKIT_POLICY" ] || SHAREKIT_POLICY="$(_sk_policy_value "${CLAUDE_PLUGIN_OPTION_OPERATOR_POLICY:-}")"
if [ -z "$SHAREKIT_POLICY" ]; then
  if grep -qs '^# Agent-OS Core' "${HOME:-}/.claude/CLAUDE.md" 2>/dev/null; then
    SHAREKIT_POLICY=operator
  else
    SHAREKIT_POLICY=default
  fi
fi
unset -f _sk_policy_value
export SHAREKIT_POLICY
