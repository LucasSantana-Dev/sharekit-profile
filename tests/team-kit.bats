#!/usr/bin/env bats
# tests for scripts/bootstrap-team.sh and scripts/repo-mode.sh

setup() {
  export REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  export TEST_TMP="$BATS_TEST_TMPDIR/teamkit-$$"
  # Never let the runner's own local override leak into these tests.
  export REPO_MODE_LOCAL="$TEST_TMP/no-local.sh"
  mkdir -p "$TEST_TMP/repo"
  cd "$TEST_TMP/repo"
  git init -q
  git config user.email "dev@corp.com"
  git config user.name "Dev One"
}

@test "bootstrap-team: --dry-run writes nothing" {
  run bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo" --dry-run
  [ "$status" -eq 0 ]
  [ ! -f "$TEST_TMP/repo/.harness/operators.json" ]
  [ ! -f "$TEST_TMP/repo/.agents/mode" ]
  [[ "$output" == *"DRY-RUN"* ]]
}

@test "bootstrap-team: creates operators.json, settings stub, mode marker" {
  run bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo"
  [ "$status" -eq 0 ]
  jq -e '.operators[0].emails[0] == "dev@corp.com"' "$TEST_TMP/repo/.harness/operators.json"
  jq -e '.permissions' "$TEST_TMP/repo/.claude/settings.json"
  [ "$(cat "$TEST_TMP/repo/.agents/mode")" = "cooperative" ]
}

@test "bootstrap-team: idempotent second run skips existing files" {
  bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo" >/dev/null
  run bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already done - skipping"* ]]
}

@test "repo-mode: explicit marker wins" {
  echo "cooperative" > "$TEST_TMP/repo/.agents_mode_tmp" 2>/dev/null || true
  mkdir -p "$TEST_TMP/repo/.agents"
  echo "cooperative" > "$TEST_TMP/repo/.agents/mode"
  [ "$(bash "$REPO_ROOT/scripts/repo-mode.sh" "$TEST_TMP/repo")" = "cooperative" ]
  echo "solo" > "$TEST_TMP/repo/.agents/mode"
  [ "$(bash "$REPO_ROOT/scripts/repo-mode.sh" "$TEST_TMP/repo")" = "solo" ]
}

@test "repo-mode: no remote and no marker means solo" {
  [ "$(bash "$REPO_ROOT/scripts/repo-mode.sh" "$TEST_TMP/repo")" = "solo" ]
}

@test "repo-mode: open non-tty stdin does not block git shortlog" {
  # Without an explicit revision, git shortlog reads a log from a non-tty stdin and
  # hangs until EOF. Feed an open pipe that stays open 20s; both copies must return fast.
  git commit -q --allow-empty -m init
  for script in scripts/repo-mode.sh claude/scripts/repo-mode.sh; do
    start=$SECONDS
    out=$(bash "$REPO_ROOT/$script" "$TEST_TMP/repo" < <(sleep 20))
    [ "$out" = "solo" ]
    [ $((SECONDS - start)) -lt 10 ]
  done
}

@test "repo-mode: two other recent committers means cooperative" {
  for who in "Alice:alice@corp.com" "Bob:bob@corp.com"; do
    GIT_AUTHOR_NAME="${who%%:*}" GIT_AUTHOR_EMAIL="${who#*:}" \
      git commit -q --allow-empty -m "work by ${who%%:*}"
  done
  [ "$(bash "$REPO_ROOT/scripts/repo-mode.sh" "$TEST_TMP/repo" </dev/null)" = "cooperative" ]
}

@test "repo-mode: unknown org remote defaults to cooperative" {
  git remote add origin "git@github.com:some-corp/team-repo.git"
  [ "$(bash "$REPO_ROOT/scripts/repo-mode.sh" "$TEST_TMP/repo")" = "cooperative" ]
}

@test "repo-mode: operators.json github handle makes own remote solo" {
  git remote add origin "git@github.com:dev-one/team-repo.git"
  mkdir -p "$TEST_TMP/repo/.harness"
  cat > "$TEST_TMP/repo/.harness/operators.json" <<'EOF'
{"operators": [{"name": "Dev One", "github": "dev-one", "emails": ["dev@corp.com"], "role": "owner"}]}
EOF
  [ "$(bash "$REPO_ROOT/scripts/repo-mode.sh" "$TEST_TMP/repo")" = "solo" ]
}

@test "repo-mode: local file answer wins, even before the git check" {
  plain="$TEST_TMP/plain"
  mkdir -p "$plain"
  printf '[ "$1" = "%s" ] && echo cooperative\n' "$plain" > "$TEST_TMP/local.sh"
  [ "$(REPO_MODE_LOCAL="$TEST_TMP/local.sh" bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$plain")" = "cooperative" ]
}

@test "repo-mode: failing or garbage local file falls back" {
  git remote add origin "git@github.com:some-corp/team-repo.git"
  for body in 'echo solo; exit 1' 'echo solo; echo extra' 'echo "solo "' 'echo nonsense' 'syntax ((' ''; do
    echo "$body" > "$TEST_TMP/local.sh"
    out=$(REPO_MODE_LOCAL="$TEST_TMP/local.sh" bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/repo")
    [ "$out" = "cooperative" ]
  done
}

@test "repo-mode: hanging local file is cut off, children included" {
  git remote add origin "git@github.com:some-corp/team-repo.git"
  # The child keeps the stdout pipe open: killing only the shell is not enough.
  printf 'echo solo\nsleep 30\necho late\n' > "$TEST_TMP/local.sh"
  start=$SECONDS
  out=$(REPO_MODE_LOCAL="$TEST_TMP/local.sh" bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/repo")
  [ "$out" = "cooperative" ]
  [ $((SECONDS - start)) -lt 10 ]
}

@test "repo-mode: default local file is ~/.claude/repo-mode.local.sh" {
  mkdir -p "$TEST_TMP/home/.claude"
  echo 'echo cooperative' > "$TEST_TMP/home/.claude/repo-mode.local.sh"
  out=$(env -u REPO_MODE_LOCAL HOME="$TEST_TMP/home" bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/repo")
  [ "$out" = "cooperative" ]
}

@test "repo-mode: unset HOME still answers" {
  mkdir -p "$TEST_TMP/plain"
  out=$(env -u HOME -u REPO_MODE_LOCAL bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/plain")
  [ "$out" = "solo" ]
}

@test "repo-mode: a background child does not cost the local answer" {
  echo 'sleep 6 3>&- & echo cooperative' > "$REPO_MODE_LOCAL"
  SECONDS=0
  out=$(bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/repo")
  [ "$SECONDS" -lt 3 ]
  [ "$out" = "cooperative" ]
}

@test "repo-mode: a child that leaves the process group neither stalls nor answers late" {
  echo 'perl -e "setpgrp; sleep 2; print qq(cooperative\n)" 3>&- & sleep 1' > "$REPO_MODE_LOCAL"
  SECONDS=0
  out=$(bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/repo")
  [ "$SECONDS" -lt 3 ]
  [ "$out" = "solo" ]
}

@test "repo-mode: a local answer with extra newlines is ignored" {
  printf '%s\n' 'printf "cooperative\n\n"' > "$REPO_MODE_LOCAL"
  out=$(bash "$REPO_ROOT/claude/scripts/repo-mode.sh" "$TEST_TMP/repo")
  [ "$out" = "solo" ]
}

@test "bootstrap-team: --with-review installs the ai-review workflow" {
  run bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo" --with-review
  [ "$status" -eq 0 ]
  [ -f "$TEST_TMP/repo/.github/workflows/ai-review.yml" ]
  grep -q "claude-code-action" "$TEST_TMP/repo/.github/workflows/ai-review.yml"
}

@test "bootstrap-team: --with-review is idempotent" {
  bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo" --with-review >/dev/null
  run bash "$REPO_ROOT/scripts/bootstrap-team.sh" --target "$TEST_TMP/repo" --with-review
  [ "$status" -eq 0 ]
  [[ "$output" == *"already done - skipping ai-review.yml"* ]]
}

@test "sync-agents-claude: CLAUDE.md is generated and in sync" {
  [ -f "$REPO_ROOT/CLAUDE.md" ]
  head -1 "$REPO_ROOT/CLAUDE.md" | grep -q "GENERATED from AGENTS.md"
  run bash "$REPO_ROOT/scripts/sync-agents-claude.sh" --check
  [ "$status" -eq 0 ]
}

@test "sync-agents-claude: --check fails on stale CLAUDE.md" {
  tmp="$BATS_TEST_TMPDIR/sync-$BATS_TEST_NUMBER"
  mkdir -p "$tmp/scripts"
  cp "$REPO_ROOT/scripts/sync-agents-claude.sh" "$tmp/scripts/"
  echo "# canonical" > "$tmp/AGENTS.md"
  echo "stale content" > "$tmp/CLAUDE.md"
  run bash "$tmp/scripts/sync-agents-claude.sh" --check
  [ "$status" -eq 1 ]
  [[ "$output" == *"stale"* ]]
  bash "$tmp/scripts/sync-agents-claude.sh" >/dev/null
  run bash "$tmp/scripts/sync-agents-claude.sh" --check
  [ "$status" -eq 0 ]
}

@test "adoption-panel: runs local-only and handles missing logs" {
  run bash "$REPO_ROOT/scripts/adoption-panel.sh" --days 7 --projects "$BATS_TEST_TMPDIR/no-such-dir"
  [ "$status" -eq 0 ]
  [[ "$output" == *"local-only"* ]]
  [[ "$output" == *"no session logs"* ]]
  [[ "$output" == *"nothing left this machine"* ]]
}

@test "adoption-panel: counts skill invocations from fixture logs" {
  d="$BATS_TEST_TMPDIR/panel-$BATS_TEST_NUMBER"
  mkdir -p "$d/proj"
  cat > "$d/proj/s.jsonl" <<'JSON'
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"plan"}}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"plan"}}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"verify"}}]}}
JSON
  run bash "$REPO_ROOT/scripts/adoption-panel.sh" --days 1 --projects "$d"
  [ "$status" -eq 0 ]
  [[ "$output" == *"2  plan"* ]]
  [[ "$output" == *"1  verify"* ]]
}
