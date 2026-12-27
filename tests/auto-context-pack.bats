#!/usr/bin/env bats
# Exercise the unwired context pack hook with synthetic packages only. No
# embeddings, index, model, or real user configuration is needed.
setup() {
  root="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  home="$BATS_TEST_TMPDIR/home"
  project="$BATS_TEST_TMPDIR/project with spaces"
  dev="$BATS_TEST_TMPDIR/dev"
  mkdir -p "$home/.claude/hooks" "$home/.claude/scripts" "$project" "$dev"
  hook="$home/.claude/hooks/auto-context-pack.sh"
  cp "$root/claude/hooks/auto-context-pack.sh" "$root/claude/hooks/py-resolve.sh" "$home/.claude/hooks/"
  log="$home/.claude/hooks/auto-context-pack.log"
  py_path="$(dirname "$(command -v python3)"):/usr/bin:/bin"
  prompt='please implement the parser and fix the failing test'
  payload=$(python3 -c 'import json,sys; print(json.dumps({"prompt":sys.argv[1],"cwd":sys.argv[2]}))' "$prompt" "$project")
  cp "$root/claude/scripts/repo-mode.sh" "$home/.claude/scripts/repo-mode.sh"
  fixture_git init -q
  mkdir -p "$project/.agents"
  printf 'solo\n' > "$project/.agents/mode"
  # Deliberately not the payload cwd: the public pack must use the project's
  # actual working directory for sqlrecall's process-level client selection.
  cd "$BATS_TEST_TMPDIR"
}

fixture_git() {
  env -i HOME="$home" PATH="$py_path" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$project" "$@"
}

invoke() {
  printf '%s' "$payload" | env -i HOME="$home" PATH="$py_path" DEV_ROOT="$dev" RAG_HOME="$BATS_TEST_TMPDIR/rag" "$@" /bin/bash "$hook"
}

package_fixture() {
  # A minimal installed-distribution fixture for Python's standard metadata
  # resolver. No pip/download, no package imports, and no index reads.
  venv="$BATS_TEST_TMPDIR/sqlrecall env"
  python3 -m venv --without-pip "$venv"
  pack_python="$venv/bin/python"
  site=$("$pack_python" -I -c 'import sysconfig; print(sysconfig.get_path("purelib"))')
  install_pack_fixture "${1:-sqlrecall}"
}

install_pack_fixture() {
  local package_name="${1//-/_}"
  local info="$site/$package_name-1.2.0.dist-info"
  mkdir -p "$info"
  printf 'Name: %s\nVersion: 1.2.0\n' "$1" > "$info/METADATA"
  printf 'pack.py,,\n' > "$info/RECORD"
  cat > "$site/pack.py" <<'PY'
from pathlib import Path
import sys
assert sys.argv[1] == 'please implement the parser and fix the failing test'
assert sys.argv[2:5] == ['--budget', '800', '--cwd'], sys.argv
assert len(sys.argv) == 6, sys.argv  # no --diff: do not read arbitrary changed files
assert Path(sys.argv[5]).resolve() == Path.cwd(), sys.argv
print('SQLRECALL PACK FIXTURE')
PY
}

legacy_fixture() {
  mkdir -p "$dev/rag-index/venv/bin"
  ln -s "$(command -v python3)" "$dev/rag-index/venv/bin/python"
  cat > "$dev/rag-index/pack.py" <<'PY'
import sys
assert sys.argv[2:] == ['--budget', '800', '--diff'], sys.argv
print('LEGACY PACK FIXTURE')
PY
}

@test "explicit sqlrecall interpreter runs the installed pack in the payload project" {
  package_fixture
  printf 'raise AssertionError("cwd module must not run")\n' > "$project/pack.py"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ "$output" = 'SQLRECALL PACK FIXTURE' ]
  grep -q '^green ' "$log"
}

assert_pack_skipped() {
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; return 1; }
  [ ! -e "$site/executed" ]
  tail -1 "$log" | grep -q '^no-tool '
}

check_mixed_pack() {
  package_fixture "$1"
  install_pack_fixture "$2"
  # Both distributions claim the same path. Only the last writer survives.
  printf 'from pathlib import Path\nPath(__file__).with_name("executed").touch()\nprint("%s-LAST-WRITER")\n' "$2" > "$site/pack.py"
  legacy_fixture
  assert_pack_skipped
}

@test "mixed packs refuse SQLRecall installed after LoreKite" {
  check_mixed_pack lorekite sqlrecall
}

@test "mixed packs refuse LoreKite installed after SQLRecall" {
  check_mixed_pack sqlrecall lorekite
}

@test "mixed packs refuse a conflicting shelfmark-rag installation" {
  check_mixed_pack sqlrecall shelfmark-rag
}

@test "mixed packs still conflict when the second RECORD is missing" {
  package_fixture lorekite
  install_pack_fixture sqlrecall
  rm "$site/sqlrecall-1.2.0.dist-info/RECORD"
  assert_pack_skipped
}

@test "a lone package with missing metadata cannot supply a pack" {
  package_fixture lorekite
  rm "$site/lorekite-1.2.0.dist-info/METADATA"
  assert_pack_skipped
}

@test "sqlrecall route is opt-in and respects the off switch" {
  package_fixture
  run invoke
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^no-tool ' "$log"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" CLAUDE_AUTO_CONTEXT_PACK=off
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^off ' "$log"
}

@test "sqlrecall route refuses an unrelated pack module and never falls back to legacy" {
  package_fixture
  mv "$site/sqlrecall-1.2.0.dist-info" "$BATS_TEST_TMPDIR/not-installed.dist-info"
  legacy_fixture
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^no-tool ' "$log"
}

@test "sqlrecall route skips cooperative repos and fails closed on unknown repo mode" {
  package_fixture
  printf 'cooperative\n' > "$project/.agents/mode"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^coop-skip ' "$log"
  # Simulate an old runtime classifier that does not understand --strict.
  printf '#!/bin/sh\nprintf "solo\\n"\n' > "$home/.claude/scripts/repo-mode.sh"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^repo-mode-unknown ' "$log"
}

@test "sqlrecall route refuses a non-repo cwd or Git unavailable" {
  package_fixture
  plain="$BATS_TEST_TMPDIR/not a repo"; mkdir -p "$plain"
  original_payload="$payload"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"prompt":sys.argv[1],"cwd":sys.argv[2]}))' "$prompt" "$plain")
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
  printf 'gitdir: /nonexistent/fixture\n' > "$plain/.git"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
  payload="$original_payload"
  stubs="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$stubs"
  printf '#!/bin/sh\nexit 127\n' > "$stubs/git"; chmod +x "$stubs/git"
  py_path="$stubs:$py_path"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
}

@test "sqlrecall route never borrows its solo PWD for missing, nonstring, relative or invalid event cwd" {
  package_fixture
  mkdir -p "$project/42" "$project/child" "$BATS_TEST_TMPDIR/rag"
  cat > "$site/pack.py" <<'PY'
from pathlib import Path
import os
Path(os.environ["RAG_HOME"], "pack-called").touch()
print("UNEXPECTED PACK")
PY
  cd "$project"  # A genuinely solo repo: the legacy PWD fallback would run here.
  bad=0
  for item in '{}' '{"cwd":null}' '{"cwd":""}' '{"cwd":42}' '{"cwd":[]}' '{"cwd":"child"}' '{"cwd":"/nonexistent/fixture"}' '{"cwd":"/bad\npath"}'; do
    payload=$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); d["prompt"]=sys.argv[2]; print(json.dumps(d))' "$item" "$prompt")
    run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
    if [ "$status" -ne 0 ] || [ -n "$output" ] || [ -e "$BATS_TEST_TMPDIR/rag/pack-called" ]; then
      echo "unsafe cwd accepted: $item" >&2
      bad=1
    fi
    rm -f "$BATS_TEST_TMPDIR/rag/pack-called"
  done
  [ "$bad" -eq 0 ]
}

@test "sqlrecall route rejects missing event cwd before the graph fallback too" {
  package_fixture
  mkdir -p "$project/graphify-out" "$BATS_TEST_TMPDIR/rag"
  printf '{}' > "$project/graphify-out/graph.json"
  stubs="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$stubs"
  cat > "$stubs/graphify" <<'SH'
#!/bin/sh
touch "$RAG_HOME/graph-called"
printf 'UNEXPECTED GRAPH\n'
SH
  chmod +x "$stubs/graphify"
  py_path="$stubs:$py_path"
  cd "$project"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"prompt":sys.argv[1]}))' "$prompt")
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; [ ! -e "$BATS_TEST_TMPDIR/rag/graph-called" ]
}

@test "sqlrecall route requires an explicit local marker for a no-remote repo" {
  package_fixture
  mv "$project/.agents/mode" "$BATS_TEST_TMPDIR/saved-mode"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
  mv "$BATS_TEST_TMPDIR/saved-mode" "$project/.agents/mode"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ "$output" = 'SQLRECALL PACK FIXTURE' ]
  fixture_git add .agents/mode
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
}

@test "sqlrecall route verifies solo origin and rejects remote lookup or shortlog failures" {
  package_fixture
  mv "$project/.agents/mode" "$BATS_TEST_TMPDIR/saved-mode"
  fixture_git -c user.name='Lucas' -c user.email='t@example.com' commit -q --allow-empty -m init
  fixture_git remote add origin https://github.com/example/fixture.git
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" SOLO_OWNERS=example
  [ "$status" -eq 0 ]; [ "$output" = 'SQLRECALL PACK FIXTURE' ]
  stubs="$BATS_TEST_TMPDIR/stubs"; mkdir -p "$stubs"
  real_git=$(command -v git)
  for broken in remote: remote:get-url shortlog:-sne; do
    cat > "$stubs/git" <<SH
#!/bin/sh
case "\${3:-}:\${4:-}" in $broken) exit 1 ;; esac
exec "$real_git" "\$@"
SH
    chmod +x "$stubs/git"
    run invoke "SQLRECALL_PACK_PYTHON=$pack_python" "PATH=$stubs:$py_path" SOLO_OWNERS=example
    [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
  done
}

@test "sqlrecall route rejects Git location override and keeps local cooperative veto" {
  package_fixture
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" "GIT_DIR=$project/.git"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^repo-mode-unknown ' "$log"
  # Even with a local solo marker, a machine-local cooperative override wins.
  printf '#!/bin/sh\nprintf "cooperative\\n"\n' > "$home/.claude/repo-mode.local.sh"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]; [ -z "$output" ]; grep -q '^coop-skip ' "$log"
}

@test "sqlrecall output cap counts UTF-8 bytes including final newline" {
  package_fixture
  utf8=$(locale -a | awk 'tolower($0) ~ /^en_us\.utf-?8$|^c\.utf-?8$/ { print; exit }')
  [ -n "$utf8" ] || skip "UTF-8 locale unavailable"
  printf 'print("á" * 1750)\n' > "$site/pack.py"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" "LC_ALL=$utf8"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  grep -q 'pack-bytes=3501 (discarded)' "$log"
  printf 'print("á" * 1749 + "x")\n' > "$site/pack.py"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" "LC_ALL=$utf8"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -c | tr -d '[:space:]')" -eq 3500 ]
  grep -q '^green .*pack-bytes=3500' "$log"
}

@test "sqlrecall route discards oversize or partially failed pack output" {
  package_fixture
  printf 'print("x" * 3600)\n' > "$site/pack.py"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^oversize ' "$log"
  printf 'print("partial failure")\nraise SystemExit(1)\n' > "$site/pack.py"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^timeout ' "$log"
}

@test "existing DEV_ROOT pack still works without the new opt-in" {
  legacy_fixture
  run invoke
  [ "$status" -eq 0 ]
  [ "$output" = 'LEGACY PACK FIXTURE' ]
  plain="$BATS_TEST_TMPDIR/legacy non-repo"; mkdir -p "$plain"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"prompt":sys.argv[1],"cwd":sys.argv[2]}))' "$prompt" "$plain")
  run invoke
  [ "$status" -eq 0 ]
  [ "$output" = 'LEGACY PACK FIXTURE' ]
  cd "$project"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"prompt":sys.argv[1]}))' "$prompt")
  run invoke
  [ "$status" -eq 0 ]; [ "$output" = 'LEGACY PACK FIXTURE' ]
}

check_plugin_pack() {
  package_fixture "$1"
  home="$BATS_TEST_TMPDIR/clean home"
  mkdir -p "$home"
  plugin="$BATS_TEST_TMPDIR/unpacked plugin"
  bash "$root/scripts/build-plugin-zip.sh" "$BATS_TEST_TMPDIR/plugin.zip"
  unzip -q "$BATS_TEST_TMPDIR/plugin.zip" -d "$plugin"
  hook="$plugin/hooks/auto-context-pack.sh"
  log="$home/.claude/hooks/auto-context-pack.log"
  run grep -Fq 'auto-context-pack.sh' "$plugin/hooks/hooks.json"
  [ "$status" -eq 1 ]

  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" "CLAUDE_PLUGIN_ROOT=$plugin"
  [ "$status" -eq 0 ]
  [ "$output" = 'SQLRECALL PACK FIXTURE' ] || { cat "$log"; return 1; }
  cmp "$root/claude/scripts/repo-mode.sh" "$plugin/scripts/repo-mode.sh"

  printf 'cooperative\n' > "$project/.agents/mode"
  run invoke "SQLRECALL_PACK_PYTHON=$pack_python" "CLAUDE_PLUGIN_ROOT=$plugin"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '^coop-skip ' "$log"
}

@test "uploaded plugin can run the optional LoreKite hook without a profile install" {
  check_plugin_pack lorekite
}

@test "uploaded plugin can run the optional sqlrecall hook without a profile install" {
  check_plugin_pack sqlrecall
}
