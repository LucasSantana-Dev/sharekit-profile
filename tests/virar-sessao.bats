#!/usr/bin/env bats
# /virar-sessao: the hook that orders it and the handoffs script that marks the resume.

setup() { REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"; }

@test "session-length-guard: orders /virar-sessao and never blocks the prompt" {
  run python3 -I "$REPO_ROOT/tests/fixtures/session_length_guard_check.py" "$REPO_ROOT/claude/hooks/session-length-guard.sh"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  ! grep -qE '"decision"|travada' "$REPO_ROOT/claude/hooks/session-length-guard.sh"
}

@test "handoffs: list, one-shot resume mark and SessionStart output" {
  run python3 -I "$REPO_ROOT/claude/skills/handoff/tests/test_handoffs.py"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}
