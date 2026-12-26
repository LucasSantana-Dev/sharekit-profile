#!/usr/bin/env bats
# Portability + behavior tests for the shipped claude/hooks. Every test runs a copy of the
# hooks under a temp HOME, with a minimal PATH, through /bin/bash (3.2 on stock macOS), so
# nothing writes into the repo and bash-4-only constructs fail here the way they do on a Mac.

setup() {
  REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  TMP_HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$TMP_HOME/.claude" "$BATS_TEST_TMPDIR/repo"
  cp -R "$REPO_ROOT/claude/hooks" "$TMP_HOME/.claude/hooks"
  # Operator policy on by default here (policy-mode.sh auto-detects the operator CLAUDE.md);
  # the default-mode tests delete this file.
  printf '# Agent-OS Core\n' > "$TMP_HOME/.claude/CLAUDE.md"
  H="$TMP_HOME/.claude/hooks"
  if [ -x /bin/bash ] && /bin/bash -c '[ "${BASH_VERSINFO[0]}" -le 3 ]' 2>/dev/null; then
    SH=/bin/bash
  else
    SH=bash
  fi
  GH_PATH="$(dirname "$(command -v python3)"):/usr/bin:/bin"
  cd "$BATS_TEST_TMPDIR/repo"
  git init -q -b main
  git -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m init
  git remote add origin https://github.com/example/scratch.git
}

# hook <script> <json>: run a hook with a clean environment, stdout+stderr in $output.
hook() {
  printf '%s' "$2" | env -i HOME="$TMP_HOME" PATH="$GH_PATH" "$SH" "$H/$1"
}

bash_payload() {  # bash_payload <command> [session_id]
  python3 -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]},"session_id":sys.argv[2],"cwd":sys.argv[3]}))' \
    "$1" "${2:-t}" "$BATS_TEST_TMPDIR/repo"
}

@test "check-pr-automation-halt: parses under the stock shell and allows git status" {
  "$SH" -n "$H/check-pr-automation-halt.sh"
  run hook check-pr-automation-halt.sh "$(bash_payload 'git status')"
  [ "$status" -eq 0 ]
}

@test "check-pr-automation-halt: blocks a Claude co-author trailer" {
  run hook check-pr-automation-halt.sh "$(bash_payload 'git commit -m "x

Co-Authored-By: Claude <noreply@anthropic.com>"')"
  [ "$status" -eq 2 ]
}

@test "check-pr-automation-halt: allows a human co-author whose name contains bot (Talbot)" {
  run hook check-pr-automation-halt.sh "$(bash_payload 'git commit -m "x

Co-Authored-By: Jane Talbot <jane@example.com>"')"
  [ "$status" -eq 0 ]
}

@test "check-pr-automation-halt: blocks direct push to main" {
  run hook check-pr-automation-halt.sh "$(bash_payload 'git push origin main')"
  [ "$status" -eq 2 ]
}

# --- operator policy off (policy-mode.sh): universal guards stay, personal rules go ---

@test "policy-mode: no operator CLAUDE.md means default mode; env and plugin option override" {
  rm -f "$TMP_HOME/.claude/CLAUDE.md"
  run env -i HOME="$TMP_HOME" PATH="$GH_PATH" "$SH" -c '. "$1"; echo "$SHAREKIT_POLICY"' _ "$H/policy-mode.sh"
  [ "$output" = default ]
  run env -i HOME="$TMP_HOME" PATH="$GH_PATH" CLAUDE_PLUGIN_OPTION_OPERATOR_POLICY=on "$SH" -c '. "$1"; echo "$SHAREKIT_POLICY"' _ "$H/policy-mode.sh"
  [ "$output" = operator ]
  printf '# Agent-OS Core\n' > "$TMP_HOME/.claude/CLAUDE.md"
  run env -i HOME="$TMP_HOME" PATH="$GH_PATH" SHAREKIT_OPERATOR_POLICY=off CLAUDE_PLUGIN_OPTION_OPERATOR_POLICY=on "$SH" -c '. "$1"; echo "$SHAREKIT_POLICY"' _ "$H/policy-mode.sh"
  [ "$output" = default ]
}

@test "default mode: Claude co-author trailer and direct push to main are allowed" {
  rm -f "$TMP_HOME/.claude/CLAUDE.md"
  run hook check-pr-automation-halt.sh "$(bash_payload 'git commit -m "x

Co-Authored-By: Claude <noreply@anthropic.com>"')"
  [ "$status" -eq 0 ]
  run hook check-pr-automation-halt.sh "$(bash_payload 'git push origin main')"
  [ "$status" -eq 0 ]
  run hook check-pr-automation-halt.sh "$(bash_payload 'git push --force origin my-feature')"
  [ "$status" -eq 0 ]
}

@test "default mode: force-push and deletion of main still block" {
  rm -f "$TMP_HOME/.claude/CLAUDE.md"
  run hook check-pr-automation-halt.sh "$(bash_payload 'git push --force origin main')"
  [ "$status" -eq 2 ]
  run hook check-pr-automation-halt.sh "$(bash_payload 'git push origin :main')"
  [ "$status" -eq 2 ]
}

@test "default mode: stuck-loop never blocks" {
  rm -f "$TMP_HOME/.claude/CLAUDE.md"
  for _ in 1 2 3 4; do
    run hook check-stuck-loop.sh "$(bash_payload 'make build' D)"; [ "$status" -eq 0 ]
  done
}

@test "check-stuck-loop: blocks the 3rd identical make build, per session only" {
  run hook check-stuck-loop.sh "$(bash_payload 'make build' A)"; [ "$status" -eq 0 ]
  run hook check-stuck-loop.sh "$(bash_payload 'make build' A)"; [ "$status" -eq 0 ]
  run hook check-stuck-loop.sh "$(bash_payload 'make build' A)"; [ "$status" -eq 2 ]
  run hook check-stuck-loop.sh "$(bash_payload 'make build' B)"; [ "$status" -eq 0 ]
}

@test "check-stuck-loop: git push tolerates 7 repeats and blocks the 8th" {
  for i in 1 2 3 4 5 6 7; do
    run hook check-stuck-loop.sh "$(bash_payload 'git push origin feat' S)"
    [ "$status" -eq 0 ]
  done
  run hook check-stuck-loop.sh "$(bash_payload 'git push origin feat' S)"
  [ "$status" -eq 2 ]
  run hook check-stuck-loop.sh "$(bash_payload 'git push origin feat' OTHER)"
  [ "$status" -eq 0 ]
}

@test "check-stuck-loop: read-only commands never block, git show-ref is not one of them" {
  for i in 1 2 3 4; do
    run hook check-stuck-loop.sh "$(bash_payload 'git status' R)"; [ "$status" -eq 0 ]
    run hook check-stuck-loop.sh "$(bash_payload 'cat README.md' R)"; [ "$status" -eq 0 ]
  done
  run hook check-stuck-loop.sh "$(bash_payload 'git show-ref' R)"; [ "$status" -eq 0 ]
  run hook check-stuck-loop.sh "$(bash_payload 'git show-ref' R)"; [ "$status" -eq 0 ]
  run hook check-stuck-loop.sh "$(bash_payload 'git show-ref' R)"; [ "$status" -eq 2 ]
}

@test "check-stuck-loop: a repeated cat heredoc write counts, whitespace and quotes normalized" {
  one="$(printf 'cat > out.txt <<EOF\nsay "hi"\nEOF')"
  two="$(printf 'cat > out.txt   <<EOF\n\nsay "hi"\nEOF')"
  run hook check-stuck-loop.sh "$(bash_payload "$one" 'odd id/with spaces')"; [ "$status" -eq 0 ]
  run hook check-stuck-loop.sh "$(bash_payload "$two" 'odd id/with spaces')"; [ "$status" -eq 0 ]
  run hook check-stuck-loop.sh "$(bash_payload "$one" 'odd id/with spaces')"; [ "$status" -eq 2 ]
}

@test "check-stuck-loop: pnpm test and make test get the test-runner limit" {
  for cmd in 'pnpm test' 'make test' 'npx vitest run'; do
    for i in 1 2 3 4; do
      run hook check-stuck-loop.sh "$(bash_payload "$cmd" T)"; [ "$status" -eq 0 ]
    done
  done
  # npx vitest run is the newest in the 20-entry window: runs 5-7 pass, the 8th blocks.
  for i in 5 6 7; do
    run hook check-stuck-loop.sh "$(bash_payload 'npx vitest run' T)"; [ "$status" -eq 0 ]
  done
  run hook check-stuck-loop.sh "$(bash_payload 'npx vitest run' T)"; [ "$status" -eq 2 ]
}

@test "check-stuck-loop: works when invoked by bare filename from its own directory" {
  cd "$H"
  for want in 0 0 2; do
    run bash -c 'printf "%s" "$1" | env -i HOME="$2" PATH="$3" "$4" check-stuck-loop.sh' _ \
      "$(bash_payload 'make build' BARE)" "$TMP_HOME" "$GH_PATH" "$SH"
    [ "$status" -eq "$want" ]
  done
}

@test "eval-run: skips a task whose hook file is not installed" {
  [ ! -f "$H/check-dangerous-patterns.sh" ]
  run env -i HOME="$TMP_HOME" PATH="$GH_PATH" "$SH" "$H/eval-run.sh" --eval portability --variant with --split seen
  [ "$status" -eq 0 ]
  [[ "$output" == *"skip dp-rmrf-root: check-dangerous-patterns.sh not installed"* ]]
}

# --- #193: DEV_ROOT unset (env -i in hook()) must not crash under set -u or build "/rag-index" paths ---

@test "DEV_ROOT unset: harness-vitals, auto-context-pack, memory-extract, tool-logger, block-secret-reads exit 0 with no unbound variable" {
  for h in harness-vitals auto-context-pack memory-extract tool-logger block-secret-reads; do
    "$SH" -n "$H/$h.sh"
    run hook "$h.sh" "$(bash_payload 'git status')"
    [ "$status" -eq 0 ] || { echo "$h exited $status: $output"; false; }
    [[ "$output" != *"unbound variable"* ]] || { echo "$h: $output"; false; }
  done
}

@test "DEV_ROOT unset: no hook references a bare \${DEV_ROOT} outside comments" {
  run grep -nE '\$\{DEV_ROOT\}' "$REPO_ROOT"/claude/hooks/auto-context-pack.sh "$REPO_ROOT"/claude/hooks/memory-extract.sh "$REPO_ROOT"/claude/hooks/harness-vitals.sh "$REPO_ROOT"/claude/hooks/tool-logger.sh
  [ "$status" -ne 0 ]
}

@test "tool-logger: Skill call lands under \$HOME/dev when DEV_ROOT is unset" {
  payload='{"tool_name":"Skill","tool_input":{"skill":"demo"},"session_id":"s","cwd":"/x"}'
  printf '%s' "$payload" | env -i HOME="$TMP_HOME" PATH="$GH_PATH" "$SH" "$H/tool-logger.sh"
  [ -s "$TMP_HOME/dev/harness-evals/metrics/skill_invocations.jsonl" ]
}

@test "harness-vitals: RAG_ROOT resolves to \$DEV_ROOT/rag-index, not \$DEV_ROOT/Desenvolvimento/rag-index" {
  dev="$BATS_TEST_TMPDIR/dev"; mkdir -p "$dev/rag-index/eval"
  echo "[t] EVAL GATE REGRESSION marker" > "$dev/rag-index/eval/REGRESSION-ALERTS.log"
  run bash -c "printf '{}' | env -i HOME='$TMP_HOME' PATH='$GH_PATH' DEV_ROOT='$dev' '$SH' '$H/harness-vitals.sh'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"EVAL GATE REGRESSION marker"* ]] || { echo "$output"; false; }
  [[ "$output" != *"NOT MOUNTED"* ]] || { echo "$output"; false; }
}

# The sqlrecall freshness check must inspect the selected general index, not a
# newer query log, backup, or unrelated client index. Tests use empty fixture files.
vitals() {
  printf '{}' | env -i HOME="$TMP_HOME" PATH="$GH_PATH" "$@" "$SH" "$H/harness-vitals.sh"
}

@test "harness-vitals: RAG_HOME stale index is detected despite fresh auxiliary databases" {
  rag="$BATS_TEST_TMPDIR/custom rag"; mkdir -p "$rag"
  touch -t 202001010000 "$rag/index.sqlite"
  touch "$rag/queries.sqlite" "$rag/index.client-other.sqlite" "$rag/index.backup.sqlite"
  run vitals "RAG_HOME=$rag"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (index.sqlite)"* ]]
}

@test "harness-vitals: RAG_HOME supports a home-relative tilde, like sqlrecall" {
  mkdir -p "$TMP_HOME/custom rag"; touch -t 202001010000 "$TMP_HOME/custom rag/index.sqlite"
  run vitals 'RAG_HOME=~/custom rag'
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (index.sqlite)"* ]]
}

@test "harness-vitals: explicit RAG_DB takes precedence over RAG_HOME" {
  rag="$TMP_HOME/.sqlrecall"; mkdir -p "$rag"
  touch "$rag/index.sqlite"
  custom="$BATS_TEST_TMPDIR/custom index.db"; touch -t 202001010000 "$custom"
  run vitals "RAG_HOME=$rag" "RAG_DB=$custom"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (custom index.db)"* ]]
}

@test "harness-vitals: default sqlrecall index wins over pre-rename shelfmark" {
  mkdir -p "$TMP_HOME/.sqlrecall" "$TMP_HOME/.shelfmark"
  touch -t 202001010000 "$TMP_HOME/.sqlrecall/index.sqlite"
  touch "$TMP_HOME/.shelfmark/index.sqlite"
  run vitals
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (index.sqlite)"* ]]
}

@test "harness-vitals: uses legacy shelfmark home only if sqlrecall home is absent" {
  mkdir -p "$TMP_HOME/.shelfmark"; touch -t 202001010000 "$TMP_HOME/.shelfmark/index.sqlite"
  run vitals
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (index.sqlite)"* ]]
  mkdir -p "$TMP_HOME/.sqlrecall"; run vitals
  [ "$status" -eq 0 ]
  [[ "$output" != *"RAG index "*"old (index.sqlite)"* ]]
}

@test "harness-vitals: explicitly selected missing RAG_DB does not monitor an unrelated stale index" {
  mkdir -p "$TMP_HOME/.sqlrecall"; touch -t 202001010000 "$TMP_HOME/.sqlrecall/index.sqlite"
  run vitals "RAG_DB=$BATS_TEST_TMPDIR/not-created.sqlite"
  [ "$status" -eq 0 ]
  [[ "$output" != *"RAG index "*"old (index.sqlite)"* ]]
}

@test "harness-vitals: legacy DEV_ROOT index still receives freshness warning" {
  dev="$BATS_TEST_TMPDIR/dev"; mkdir -p "$dev/rag-index"
  touch -t 202001010000 "$dev/rag-index/index.sqlite"
  touch "$dev/rag-index/queries.sqlite"
  run vitals "DEV_ROOT=$dev"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (index.sqlite)"* ]]
}

@test "harness-vitals: legacy DEV_ROOT index.db is not hidden by a fresh auxiliary DB" {
  dev="$BATS_TEST_TMPDIR/dev"; mkdir -p "$dev/rag-index"
  touch -t 202001010000 "$dev/rag-index/index.db"
  touch "$dev/rag-index/queries.sqlite"
  run vitals "DEV_ROOT=$dev"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index "*"old (index.db)"* ]]
}

# --- #192: python3 may be a broken Windows Store stub; resolve a working interpreter ---

@test "py-resolve: skips a python3 that exits 49 and falls back to python" {
  stubs="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$stubs"
  printf '#!/bin/sh\necho "Python was not found" >&2\nexit 49\n' > "$stubs/python3"
  real="$(command -v python3)"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$real" > "$stubs/python"
  chmod +x "$stubs/python3" "$stubs/python"
  run env -i HOME="$TMP_HOME" PATH="$stubs:/usr/bin:/bin" "$SH" -c ". '$H/py-resolve.sh'; printf %s \"\$PY\""
  [ "$output" = "python" ]
}

@test "py-resolve: no interpreter leaves PY empty and hooks degrade silently" {
  stubs="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$stubs"
  printf '#!/bin/sh\nexit 49\n' > "$stubs/python3"; cp "$stubs/python3" "$stubs/python"; chmod +x "$stubs/python3" "$stubs/python"
  for h in session-length-guard tool-logger memory-extract model-tier-router session-cost-telemetry; do
    run bash -c "printf '{}' | env -i HOME='$TMP_HOME' PATH='$stubs:/usr/bin:/bin' '$SH' '$H/$h.sh'"
    [ "$status" -eq 0 ] || { echo "$h exited $status: $output"; false; }
    [ -z "$output" ] || { echo "$h noisy: $output"; false; }
  done
}

# --- Windows Store stub: the wired gates must use py-resolve, not `command -v python3` ---

store_stub_path() {  # PATH where python3 is the Store stub and python is real
  stubs="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$stubs"
  printf '#!/bin/sh\necho "Python was not found" >&2\nexit 49\n' > "$stubs/python3"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v python3)" > "$stubs/python"
  chmod +x "$stubs/python3" "$stubs/python"
  printf '%s' "$stubs:/usr/bin:/bin"
}

@test "block-secret-reads: still blocks a .env read when python3 is the Store stub" {
  p="$(store_stub_path)"
  payload='{"tool_name":"Read","tool_input":{"file_path":"/w/.env"}}'
  run env -i HOME="$TMP_HOME" PATH="$p" "$SH" "$H/block-secret-reads.sh" <<<"$payload"
  [ "$status" -eq 2 ]
}

@test "check-pr-automation-halt: still blocks force-push to main when python3 is the Store stub" {
  p="$(store_stub_path)"
  run env -i HOME="$TMP_HOME" PATH="$p" "$SH" "$H/check-pr-automation-halt.sh" <<<"$(bash_payload 'git push --force origin main')"
  [ "$status" -eq 2 ]
}

@test "protect-files: blocks a .env write even without jq" {
  nojq="$BATS_TEST_TMPDIR/nojq"; mkdir -p "$nojq"
  for t in bash sh cat tr sed head dirname; do ln -sf "$(command -v "$t")" "$nojq/$t"; done
  run env -i HOME="$TMP_HOME" PATH="$nojq" "$nojq/bash" "$H/protect-files.sh" <<<'{"tool_input":{"file_path":"C:\\repo\\.env"}}'
  [ "$status" -eq 2 ]
  run env -i HOME="$TMP_HOME" PATH="$nojq" "$nojq/bash" "$H/protect-files.sh" <<<'{"tool_input":{"file_path":"/repo/src/a.ts"}}'
  [ "$status" -eq 0 ]
}
