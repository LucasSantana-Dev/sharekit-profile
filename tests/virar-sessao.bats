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

@test "handoff-resume: wired without a matcher, resumes once, silent without a mark" {
  export HOME="$BATS_TEST_TMPDIR/home" CLAUDE_PLUGIN_ROOT="$REPO_ROOT/claude" CLAUDE_CODE_HOST_SESSION_ID=local_abc
  export GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"
  local handoffs="$REPO_ROOT/claude/skills/handoff/bin/handoffs" file cmd
  mkdir -p "$HOME/.claude/hooks" "$HOME/.claude/skills" "$HOME/.claude/handoffs/proj" "$BATS_TEST_TMPDIR/proj"
  cp "$REPO_ROOT/claude/hooks/handoff-resume.sh" "$REPO_ROOT/claude/hooks/py-resolve.sh" "$HOME/.claude/hooks/"
  cp -R "$REPO_ROOT/claude/skills/handoff" "$HOME/.claude/skills/"
  printf '# Demo\n' > "$HOME/.claude/handoffs/proj/demo.md"
  cd "$BATS_TEST_TMPDIR/proj"
  hook() { printf '{"source":"%s"}' "$1" | bash -c "$cmd"; }
  # A python3 that only leaves a trace: without a mark the hook must exit before starting Python.
  mkdir -p "$BATS_TEST_TMPDIR/fake"
  printf '#!/bin/sh\ntouch "%s/python-ran"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/fake/python3"
  chmod +x "$BATS_TEST_TMPDIR/fake/python3"

  for file in hooks/hooks.json settings.json; do
    cmd="$(jq -r '.hooks.SessionStart[] | select(has("matcher") | not) | .hooks[].command | select(contains("/handoff-resume.sh"))' "$REPO_ROOT/claude/$file")"
    [ -n "$cmd" ] || { echo "$file does not wire handoff-resume.sh without a matcher"; false; }
    [ -z "$(hook startup)" ]    # an open handoff alone is not announced
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" hook startup
    [ ! -e "$BATS_TEST_TMPDIR/python-ran" ]
    "$handoffs" virar demo
    hook startup | jq -e '.hookSpecificOutput.initialUserMessage == "/retomar demo"'
    [ -z "$(hook startup)" ]    # one shot
    "$handoffs" virar demo
    [ -z "$(hook compact)" ]    # clear refused: compact drops the mark in silence
    [ -z "$(hook startup)" ]
  done
}

@test "handoff and resume v1: run the shared CLI example against a private mock queue" {
  local skills="$REPO_ROOT/claude/skills" guide="$REPO_ROOT/claude/skills/handoff/references/v1.md"
  for name in handoff resume; do
    ref=$(sed -n 's/.*\[structured workflow\](\([^)]*\)).*/\1/p' "$skills/$name/SKILL.md")
    [ "$skills/$name/$ref" -ef "$guide" ]
  done
  cd "$BATS_TEST_TMPDIR"
  export HOME="$PWD" DB="$PWD/private queue" LAYER=demo PROJECT=orders WORKSPACE=backend
  export ACTOR=receiver REQUEST=retry-a DOCUMENT="$PWD/doc" RECEIPT="$PWD/receipt"
  sed -n '/^```json$/,/^```$/p' "$guide" | sed '1d;$d' > "$DOCUMENT"
  export ID
  ID=$(jq -er 'select(.schema=="handoff.v1" and .scope=={project_id:"orders",workspace:"backend"}) | .id' "$DOCUMENT")
  cat > lorekite-handoff <<'MOCK'
#!/usr/bin/env bash
set -eu
[[ "$1" == --db && "$2" == "$DB" && "$3" == --layer && "$4" == demo ]]
[[ "$5" == --project && "$6" == orders && "$7" == --workspace && "$8" == backend ]]
shift 8
case "$*" in
  emit) cmp - "$DOCUMENT" ;;
  list) echo "$ID" ;;
  "claim $ID --actor receiver --request retry-a --lease 300") echo private-receipt ;;
  "ack $ID --actor receiver"|"close $ID --actor receiver") [[ "$(cat)" == private-receipt ]] ;;
  *) exit 1 ;;
esac
echo "$1" >> calls
MOCK
  chmod +x lorekite-handoff
  sed -n '/^```bash$/,/^```$/p' "$guide" | sed '1d;$d' > example
  run env PATH="$PWD:$PATH" WORKSPACE="" bash -eu example
  [ "$status" -ne 0 ] && [ ! -e calls ]
  run env PATH="$PWD:$PATH" bash -eu example
  [ "$status" -eq 0 ]
  [ "$output" = "$ID" ]
  [ "$(paste -sd, calls)" = emit,list,claim,ack,close ]
  [ "$(find receipt -perm 600)" = receipt ]
}
