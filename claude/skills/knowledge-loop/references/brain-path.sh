#!/bin/bash
# Resolve the knowledge-brain clone. Sourced by mount-guard.sh and push-protocol.sh.
#
# Sets:
#   BRAIN           path of the clone (may not exist; check "$BRAIN/.git")
#   BRAIN_CLOUD     1 in a Claude Code cloud session (CLAUDE_CODE_REMOTE=true), else 0
#   BRAIN_PUSH_MODE "direct" (commit and push to the brain's default branch) or
#                   "pr" (commit on a branch and open a pull request). Default: pr in
#                   the cloud, direct elsewhere; an explicit BRAIN_PUSH_MODE wins.
#
# Order: KNOWLEDGE_BRAIN_DIR, then ${DEV_ROOT:-$HOME/dev}/knowledge-brain (the local
# install), then, in the cloud only, the clones a cloud session gets: a sibling of the
# current repo, a child of the cwd, and /home/user/knowledge-brain. Why: a cloud container has no external
# drive and no DEV_ROOT; the brain is cloned next to the project repos instead
# (seen 2026-12-01 and 12-02, the loop reported "depends on the Mac's drive" and skipped).

if [ "${CLAUDE_CODE_REMOTE:-}" = "true" ]; then BRAIN_CLOUD=1; else BRAIN_CLOUD=0; fi

_brain_candidates() {
  [ -n "${KNOWLEDGE_BRAIN_DIR:-}" ] && printf '%s\n' "$KNOWLEDGE_BRAIN_DIR"
  printf '%s\n' "${DEV_ROOT:-$HOME/dev}/knowledge-brain"
  if [ "$BRAIN_CLOUD" = 1 ]; then
    top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    [ -n "$top" ] && printf '%s\n' "$(dirname "$top")/knowledge-brain"
    printf '%s\n' "$(pwd)/knowledge-brain" "$(dirname "$(pwd)")/knowledge-brain" \
      "/home/user/knowledge-brain" "$HOME/knowledge-brain"
  fi
}

BRAIN=""
while IFS= read -r cand; do
  if [ -d "$cand/.git" ]; then BRAIN="$cand"; break; fi
done <<EOF
$(_brain_candidates)
EOF
# Nothing reachable: keep the canonical local path so messages name it.
[ -n "$BRAIN" ] || BRAIN="${KNOWLEDGE_BRAIN_DIR:-${DEV_ROOT:-$HOME/dev}/knowledge-brain}"

if [ -z "${BRAIN_PUSH_MODE:-}" ]; then
  if [ "$BRAIN_CLOUD" = 1 ]; then BRAIN_PUSH_MODE=pr; else BRAIN_PUSH_MODE=direct; fi
fi
unset -f _brain_candidates
