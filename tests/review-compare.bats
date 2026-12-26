#!/usr/bin/env bats
# tests/review-compare.bats - claude/skills/review/scripts/compare.py on throwaway repos.

setup() {
  export SCRIPT="${BATS_TEST_DIRNAME}/../claude/skills/review/scripts/compare.py"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"
  REPO="$BATS_TEST_TMPDIR/repo"
  CASES="$BATS_TEST_TMPDIR/cases.jsonl"
  mkdir -p "$TMPDIR" "$REPO"
  git -C "$REPO" init -q
  git -C "$REPO" config user.email t@example.invalid
  git -C "$REPO" config user.name t
  commit 'echo hello'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  cases '{"name":"one"}'
}

commit() { # $1 = body of tool.sh
  printf '%s\n' "$1" > "$REPO/tool.sh"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm c
}

cases() { printf '%s\n' "$@" > "$CASES"; }

compare() { # options..., then -- CMD
  run python3 -I "$SCRIPT" --repo "$REPO" --old "$OLD" --cases "$CASES" "$@"
}

tool() { compare --new HEAD "$@" -- sh tool.sh; }

has() { [[ "$output" == *"$1"* ]] || { echo "missing: $1 in: $output"; return 1; }; }
hasnt() { [[ "$output" != *"$1"* ]] || { echo "unexpected: $1 in: $output"; return 1; }; }

@test "same behaviour exits 0" {
  commit 'echo hello # comment'
  tool
  [ "$status" -eq 0 ]
  has "1 cases: 1 same, 0 changed, 0 fixed, 0 broken, 0 failing, 0 not-run, 0 unstable, 0 warnings"
}

@test "changed exit code exits 1" {
  commit 'echo hello; exit 3'
  tool
  [ "$status" -eq 1 ]
  has "changed: one"
  has "old: exit 0"
  has "new: exit 3"
}

@test "changed stdout shows the input and a diff" {
  commit 'echo bye'
  cases '{"name":"one","args":["a b"],"stdin":"in"}'
  tool
  [ "$status" -eq 1 ]
  has '["a b"]'
  has 'stdin: "in"'
  has "-hello"
  has "+bye"
}

@test "changed file under {dir} is reported" {
  commit 'echo hello; echo new > "$1/out.txt"; rm "$1/gone"; echo v2 >> "$1/in"'
  git -C "$REPO" tag v1
  cases '{"name":"one","args":["{dir}"],"files":{"in":"v1\n","gone":"x","sub/kept":"k"}}'
  tool
  [ "$status" -eq 1 ]
  has "out.txt (created)"
  has "gone (deleted)"
  has "in (changed)"
  hasnt "sub/kept"
}

@test "paths of the copy, dir, HOME and TMPDIR are normalised" {
  commit 'pwd; pwd -P; echo "$1 $2 $HOME $TMPDIR"; cd "$1" && pwd -P'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'pwd; pwd -P; echo "$1 $2 $HOME $TMPDIR"; cd "$1" && pwd -P # same'
  cases '{"name":"one","args":["{dir}","{root}"]}'
  tool
  [ "$status" -eq 0 ]
  has "1 same"
}

@test "expect: broken, failing, fixed, and changed when both meet it" {
  commit 'echo "$1"; [ "$1" != broken ]'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'case "$1" in broken) exit 1;; failing) exit 1;; fixed) exit 0;; *) echo ok2;; esac'
  cases '# comment' '' \
    '{"name":"b","args":["x"],"expect":{"output":"^x$"}}' \
    '{"name":"f","args":["failing"],"expect":{"output":"never"}}' \
    '{"name":"x","args":["broken"],"expect":{"exit":1,"not_output":"zzz"}}' \
    '{"name":"c","args":["y"],"expect":{"exit":0}}'
  tool
  [ "$status" -eq 1 ]
  has "broken: b"
  has "failing: f"
  has "changed: c"
  has "changed: x"
  has "4 cases: 0 same, 2 changed, 0 fixed, 1 broken, 1 failing, 0 not-run, 0 unstable, 0 warnings"
}

@test "expect: a fixed case alone exits 0" {
  commit 'echo bye'
  cases '{"name":"one","expect":{"output":"bye","not_output":"hello"}}'
  tool
  [ "$status" -eq 0 ]
  has "fixed: one"
}

@test "unstable output is never reported as a change" {
  commit 'echo $$'
  tool
  [ "$status" -eq 1 ]
  has "unstable: one"
  has "0 changed"
  has "1 unstable"
}

@test "an unstable old version alone is not reported as a change" {
  commit 'echo $$'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'echo hello'
  tool
  [ "$status" -eq 1 ]
  has "unstable: one"
  has "0 changed"
  has "old run 2:"
}

@test "unstable case is still broken when both new runs miss expect" {
  commit 'echo $$'
  cases '{"name":"one","expect":{"output":"hello"}}'
  tool
  [ "$status" -eq 1 ]
  has "broken: one"
}

@test "working tree: uncommitted edit, untracked file and deleted file" {
  printf 'x\n' > "$REPO/doomed"
  commit 'ls; cat doomed extra ignored 2>/dev/null; true'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  printf 'ignored\n' > "$REPO/.gitignore"
  printf 'secret\n' > "$REPO/ignored"
  printf 'untracked-content\n' > "$REPO/extra"
  printf 'ls; cat doomed extra ignored 2>/dev/null; echo edited\n' > "$REPO/tool.sh"
  rm "$REPO/doomed"
  compare -- sh tool.sh
  [ "$status" -eq 1 ]
  has "+untracked-content"
  has "+edited"
  has "-doomed"
  has "-x"
  hasnt "secret"
}

@test "export-ignore files are present in a commit copy" {
  printf 'hidden export-ignore\n' > "$REPO/.gitattributes"
  printf 'h1\n' > "$REPO/hidden"
  commit 'cat hidden'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  printf 'h2\n' > "$REPO/hidden"
  commit 'cat hidden'
  tool
  [ "$status" -eq 1 ]
  has "-h1"
  has "+h2"
}

not_compared() {
  [ "$status" -eq 2 ]
  has "NOT COMPARED: $1"
  hasnt " same"
}

@test "missing command is not compared" {
  commit 'echo bye'
  compare --new HEAD -- ./no-such-program
  not_compared "the command cannot start"
}

@test "a version whose every run ends in 126 or 127 is not compared" {
  commit 'exit 127'
  cases '{"name":"one","expect":{"not_output":"zzz"}}'
  tool
  not_compared "every run of the new version timed out or ended in 126 or 127"
}

@test "a version whose every run times out or ends in 126 or 127 is not compared" {
  commit 'case "$1" in slow) sleep 30;; *) exit 127;; esac'
  cases '{"name":"a","args":["slow"]}' '{"name":"b","args":["x"]}'
  tool --timeout 1
  not_compared "every run of the new version timed out or ended in 126 or 127"
}

@test "identical refs and a clean working tree are not compared" {
  tool
  not_compared "both versions have identical content"
  compare -- sh tool.sh
  not_compared "both versions have identical content"
}

@test "JSON reports a comparison that did not run without a false clean result" {
  tool --json
  [ "$status" -eq 2 ]
  printf '%s' "$output" | python3 -I -c '
import json, sys
result = json.load(sys.stdin)
assert result["status"] == "not-compared"
assert "identical content" in result["reason"]
assert "summary" not in result and "cases" not in result'
  commit 'echo bye'
  compare --new HEAD --json -- ./no-such-program
  [ "$status" -eq 2 ]
  printf '%s' "$output" | python3 -I -c '
import json, sys
result = json.load(sys.stdin)
assert result["status"] == "not-compared"
assert "command cannot start" in result["reason"]'
}

@test "JSON distinguishes compared results from failures" {
  commit 'echo hello # comment'
  tool --json
  [ "$status" -eq 0 ]
  printf '%s' "$output" | python3 -I -c '
import json, sys
result = json.load(sys.stdin)
assert result["status"] == "compared"
assert result["summary"]["same"] == 1 and result["total"] == 1'
}

@test "a ref that does not resolve is not compared" {
  compare --new nope -- sh tool.sh
  not_compared "ref does not resolve: nope"
}

@test "a copy that cannot be made is not compared" {
  compare --repo "$BATS_TEST_TMPDIR" -- sh tool.sh
  not_compared ""
}

@test "bad case files are rejected" {
  commit 'echo bye'
  local bad
  for bad in 'not json' '[1]' '{"name":"a","bogus":1}' '{"name":"a","args":"x"}' '{"name":"a","args":[1]}' \
    '{"name":1}' '{"args":[]}' '{"name":""}' '{"name":"a","stdin":2}' '{"name":"a","env":{"A":1}}' \
    '{"name":"a","env":{"A=B":"1"}}' '{"name":"a","files":["x"]}' '{"name":"a","files":{"/etc/x":""}}' \
    '{"name":"a","files":{"../x":""}}' '{"name":"a","files":{"d/../../x":""}}' '{"name":"a","files":{"":""}}' \
    '{"name":"a","files":{"d":"","d/e":""}}' '{"name":"a","args":["\u0000"]}' '{"name":"a","stdin":"\ud800"}' \
    '{"name":"a","expect":[]}' '{"name":"a","expect":{"exit":"0"}}' '{"name":"a","expect":{"exit":true}}' \
    '{"name":"a","expect":{"output":"("}}' '{"name":"a","expect":{"not_output":1}}' \
    '{"name":"a","expect":{"status":0}}' '{"name":"a","name":"b"}' '' '# only a comment'; do
    cases "$bad"
    tool
    [ "$status" -eq 2 ] || { echo "accepted: $bad -> $output"; return 1; }
    has "NOT COMPARED: case file" || { echo "for: $bad"; return 1; }
  done
  cases '{"name":"a"}' '{"name":"a"}'
  tool
  not_compared "case file line 2: repeated name"
}

@test "only PATH, the locale, private HOME and TMPDIR, --keep-env and case env reach the program" {
  commit 'echo "s=${SECRET_X-unset} k=${KEPT-unset} c=${FROM_CASE-unset} l=$LANG/$LC_ALL"; [ "$HOME" != "$1" ]; ls -A "$HOME" "$TMPDIR" "$1"; touch "$HOME/seen" "$TMPDIR/seen"; true'
  export SECRET_X=leak KEPT=kept
  cases '{"name":"one","args":["{dir}"],"env":{"FROM_CASE":"yes"},"expect":{"output":"s=unset k=kept c=yes l=C.UTF-8/C.UTF-8"}}'
  tool --keep-env KEPT --keep-env NOT_SET_ANYWHERE
  [ "$status" -eq 0 ]
  has "fixed: one"
  hasnt "leak"
  hasnt "+seen"
}

@test "timeout kills the whole process group, and both sides timing out is not-run" {
  commit '[ "$1" = ok ] && exit 0; sleep 30 & echo $! >> "$1"; wait'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit '[ "$1" = ok ] && exit 0; sleep 30 & echo $! >> "$1"; wait # same'
  cases "{\"name\":\"one\",\"args\":[\"$BATS_TEST_TMPDIR/pids\"]}" '{"name":"runs","args":["ok"]}'
  tool --timeout 1
  [ "$status" -eq 1 ]
  has "not-run: one"
  has "1 not-run, 0 unstable, 0 warnings"
  [ "$(wc -l < "$BATS_TEST_TMPDIR/pids")" -eq 4 ]
  local pid
  while read -r pid; do
    run kill -0 "$pid"
    [ "$status" -ne 0 ]
  done < "$BATS_TEST_TMPDIR/pids"
}

@test "a run that times out or dies by signal never meets expect" {
  commit 'echo BAD'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'case "$1" in slow) sleep 30;; *) kill -SEGV $$;; esac'
  cases '{"name":"t","args":["slow"],"expect":{"not_output":"BAD"}}' \
    '{"name":"s","args":["crash"],"expect":{"not_output":"BAD"}}'
  tool --timeout 1
  [ "$status" -eq 1 ]
  has "new: timeout"
  has "new: signal 11"
  has "2 failing"
}

@test "a background process left by a finished run is killed" {
  commit 'sleep 30 >/dev/null 2>&1 & echo $! >> "$1"; echo bye'
  cases "{\"name\":\"one\",\"args\":[\"$BATS_TEST_TMPDIR/pids\"]}"
  tool
  local pid
  while read -r pid; do
    run kill -0 "$pid"
    [ "$status" -ne 0 ]
  done < "$BATS_TEST_TMPDIR/pids"
}

@test "interrupt kills the runs and removes the temp dir" {
  commit 'echo $$ >> "$1"; sleep 30'
  cases "{\"name\":\"one\",\"args\":[\"$BATS_TEST_TMPDIR/pids\"]}"
  python3 -I "$SCRIPT" --repo "$REPO" --old "$OLD" --cases "$CASES" -- sh tool.sh > "$BATS_TEST_TMPDIR/out" 3>&- &
  local main=$! status=0 pid
  for _ in $(seq 1 50); do [ -s "$BATS_TEST_TMPDIR/pids" ] && break; sleep 0.1; done
  kill -INT "$main"
  wait "$main" || status=$?
  [ "$status" -eq 2 ]
  grep -q "NOT COMPARED: interrupted" "$BATS_TEST_TMPDIR/out"
  [ -z "$(ls -A "$TMPDIR")" ]
  while read -r pid; do
    run kill -0 "$pid"
    [ "$status" -ne 0 ]
  done < "$BATS_TEST_TMPDIR/pids"
}

@test "cases run in parallel with --jobs" {
  commit 'sleep 1; echo "$1"'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'sleep 1; echo "$1" # same'
  cases '{"name":"a","args":["1"]}' '{"name":"b","args":["2"]}' '{"name":"c","args":["3"]}'
  local start=$SECONDS
  tool --jobs 12
  [ "$status" -eq 0 ]
  [ $((SECONDS - start)) -lt 8 ]
}

@test "a case ending in 126 or 127 does not meet expect unless expect asks for that code" {
  commit 'echo BAD'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit '[ "$1" = ok ] && exit 0; exit 127'
  cases '{"name":"ok","args":["ok"]}' '{"name":"gone","args":["x"],"expect":{"not_output":"BAD"}}' \
    '{"name":"wanted","args":["x"],"expect":{"exit":127}}'
  tool
  [ "$status" -eq 1 ]
  has "failing: gone"
  has "fixed: wanted"
}

@test "the repo is untouched and the temp dir is gone, also after exit 2" {
  state() {
    git -C "$REPO" status --porcelain
    git -C "$REPO" stash list
    git -C "$REPO" worktree list
    git -C "$REPO" count-objects -v
    cksum < "$REPO/.git/index"
  }
  printf 'x\n' > "$REPO/staged"
  git -C "$REPO" add staged
  printf 'y\n' > "$REPO/untracked"
  local before
  before="$(state)"
  compare -- sh -c 'mkdir -p locked/in && chmod 500 locked; mkdir "$HOME/h" && touch "$HOME/h/f" && chmod 000 "$HOME/h"'
  [ -z "$(ls -A "$TMPDIR")" ]
  [ "$(state)" = "$before" ]
  compare -- ./no-such-program
  [ "$status" -eq 2 ]
  [ -z "$(ls -A "$TMPDIR")" ]
  [ "$(state)" = "$before" ]
}

@test "a run that writes into the version copy is warned about" {
  commit 'for i in 1 2 3 4 5 6 7; do echo x >> "made$i"; done; echo hello'
  tool
  has "WARNING: the runs changed files in the new copy, later cases saw them: made1, made2, made3, made4, made5"
  hasnt "made6"
}

@test "Python bytecode in __pycache__ is not reported as a write, a file next to it is" {
  local write='mkdir -p pkg/__pycache__/deep; echo x >> pkg/__pycache__/m.pyc; echo x >> pkg/__pycache__/deep/n'
  mkdir "$REPO/pkg" && echo k > "$REPO/pkg/keep"
  commit "$write; echo hello"
  tool
  [ "$status" -eq 0 ]
  hasnt "WARNING"
  commit "$write; echo x >> pkg/real; echo hello"
  tool
  has "later cases saw them: pkg/real"
  hasnt "__pycache__"
}

@test "a met expect is evidence, so identical outcomes do not warn" {
  commit 'echo blocked; exit 2'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'echo blocked; exit 2 # same'
  local must='"expect":{"exit":2,"output":"blocked"}'
  cases "{\"name\":\"a\",\"stdin\":\"x\",$must}" "{\"name\":\"b\",\"stdin\":\"y\",$must}"
  tool
  [ "$status" -eq 0 ]
  has "2 same, 0 changed, 0 fixed, 0 broken, 0 failing, 0 not-run, 0 unstable, 0 warnings"
}

@test "a met expect of a failing exit code alone does not hide a mistyped command" {
  mkdir "$REPO/hooks" && echo 'import sys; sys.exit(2)' > "$REPO/hooks/guard.py"
  commit 'echo one'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  echo 'import sys; sys.exit(0)' > "$REPO/hooks/guard.py"
  commit 'echo one'
  cases '{"name":"a","stdin":"x","expect":{"exit":2}}' '{"name":"b","stdin":"y","expect":{"exit":2}}'
  compare --new HEAD -- python3 hooks/gaurd.py
  [ "$status" -eq 1 ]
  has 'add a case that must pass, or an "output" to "expect"'
  has "1 warnings"
}

@test "a hard link to a file outside the run folders leaves its mode alone" {
  local outside="$BATS_TEST_TMPDIR/outside"
  echo secret > "$outside" && chmod 200 "$outside"
  commit "ln '$outside' \"\$1/h\"; echo ok"
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit "ln '$outside' \"\$1/h\"; echo ok # same"
  compare --new HEAD -- sh tool.sh '{dir}'
  [[ "$(ls -l "$outside")" == --w-------* ]]
  [ "$status" -eq 0 ]
  has "1 same"
}

@test "a case that never ran and met no expect is not-run, with an expect too" {
  commit '[ "$1" = ok ] && exit 0; sleep 30'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit '[ "$1" = ok ] && exit 0; sleep 30 # same'
  cases '{"name":"z","args":["x"],"expect":{"output":"hi"}}' '{"name":"k","args":["ok"]}'
  tool --timeout 1
  [ "$status" -eq 1 ]
  has "not-run: z"
  has "0 failing, 1 not-run"
}

@test "directories and permissions changed in the copy are warned about" {
  mkdir "$REPO/d" && echo f > "$REPO/d/f"
  local step
  for step in 'mkdir -p made:made/' 'rm -rf d:d/' 'chmod 700 d:d/' 'chmod 600 d/f:d/f' 'chmod 700 .:./'; do
    commit "${step%:*}; echo hello"
    tool
    has "later cases saw them: ${step##*:}" || { echo "for: $step"; return 1; }
  done
  commit 'echo x >> d/new; echo hello'
  tool
  has "later cases saw them: d/new"
  hasnt "d/,"
}

@test "the mode of {dir} and what a run made unreadable are compared" {
  local step
  for step in 'chmod VALUE "$1":700:750' \
    'mkdir "$1/d"; echo VALUE > "$1/d/f"; chmod 000 "$1/d":v1:v2' \
    'echo VALUE > "$1/f"; chmod 000 "$1/f":v1:v2' \
    'echo VALUE > "$1/f"; chmod 000 "$1":v1:v2'; do
    local script="${step%:*:*}" rest="${step#"${step%:*:*}":}"
    commit "${script/VALUE/${rest%:*}}"
    OLD="$(git -C "$REPO" rev-parse HEAD)"
    commit "${script/VALUE/${rest#*:}}"
    compare --new HEAD -- sh tool.sh '{dir}'
    [ "$status" -eq 1 ] || { echo "same for: $step -> $output"; return 1; }
    has "1 changed" || return 1
  done
}

@test "a command or arg reaching the repo through a symlink is refused" {
  commit 'echo bye'
  local alias="$BATS_TEST_TMPDIR/alias"
  ln -s "$REPO" "$alias"
  compare --new HEAD -- sh "$alias/tool.sh"
  not_compared "a path into your own repo"
  cases "{\"name\":\"one\",\"args\":[\"$alias/tool.sh\"]}"
  tool
  not_compared "a path into your own repo"
}

@test "--copy gives each version its own copy, relative links resolving inside it" {
  mkdir -p "$REPO/deps" "$REPO/packages/lib"
  echo 'echo v1' > "$REPO/packages/lib/main.sh"
  ln -s ../packages/lib "$REPO/deps/lib"
  echo precious > "$REPO/deps/keep"
  echo deps/ > "$REPO/.gitignore"
  commit 'sh deps/lib/main.sh; echo clobbered > deps/keep'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  echo 'echo v2-REGRESSION' > "$REPO/packages/lib/main.sh"
  commit 'sh deps/lib/main.sh; echo clobbered > deps/keep'
  tool --copy deps
  [ "$status" -eq 1 ]
  has "+v2-REGRESSION"
  has "WARNING: the runs changed files in the new copy, later cases saw them: deps/keep"
  [ "$(cat "$REPO/deps/keep")" = precious ]
  tool --copy deps/keep
  [ "$status" -eq 1 ]
  [ "$(cat "$REPO/deps/keep")" = precious ]
  local bad
  for bad in /etc ../x . nothing-here tool.sh; do
    tool --copy "$bad"
    [ "$status" -eq 2 ] || { echo "accepted: $bad"; return 1; }
    has "NOT COMPARED: --copy"
  done
  tool --link deps
  [ "$status" -eq 2 ]
  has "unrecognized arguments"
}

@test "any warning exits 1, even when every case is same" {
  commit 'echo x >> made; echo hello'
  tool
  [ "$status" -eq 1 ]
  has "1 same, 0 changed, 0 fixed, 0 broken, 0 failing, 0 not-run, 0 unstable, 1 warnings"
}

@test "a case that never ran on either side is not-run, unless expect asks for that code" {
  commit '[ "$1" = ok ] && exit 0; [ "$1" = crash ] && kill -SEGV $$; exit 127'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit '[ "$1" = ok ] && exit 0; [ "$1" = crash ] && kill -SEGV $$; exit 127 # same'
  cases '{"name":"ok","args":["ok"]}' '{"name":"dead","args":["x"]}' '{"name":"crashed","args":["crash"]}' \
    '{"name":"wanted","args":["x"],"expect":{"exit":127}}'
  tool
  [ "$status" -eq 1 ]
  has "not-run: dead"
  has "not-run: crashed"
  has "2 same, 0 changed, 0 fixed, 0 broken, 0 failing, 2 not-run"
}

@test "nothing shows that the code ran: no exit 0 and no met expect is not compared" {
  commit 'exit 1'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'exit 1 # same'
  tool
  not_compared "nothing shows that the code ran"
  has 'add expect {"exit": N}'
  cases '{"name":"one","expect":{"not_output":"zzz"}}'
  tool
  not_compared "nothing shows that the code ran"
}

@test "a guard whose only case expects exit 2 still compares" {
  commit 'exit 2'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'exit 2 # same'
  cases '{"name":"blocks","expect":{"exit":2}}'
  tool
  [ "$status" -eq 0 ]
  has "1 same"
}

@test "a path into the user's own repo is refused" {
  commit 'echo bye'
  local real link="$BATS_TEST_TMPDIR/link" bad
  real="$(cd "$REPO" && pwd -P)"
  ln -s "$REPO" "$link"
  for bad in "$REPO/tool.sh" "$real/tool.sh" "--f=$REPO" "-I$real/inc"; do
    compare --new HEAD -- sh tool.sh "$bad"
    [ "$status" -eq 2 ] || { echo "accepted in CMD: $bad"; return 1; }
    has "use {root}"
    cases "{\"name\":\"one\",\"args\":[\"$bad\"]}"
    tool
    [ "$status" -eq 2 ] || { echo "accepted in args: $bad"; return 1; }
    cases '{"name":"one"}'
  done
  run python3 -I "$SCRIPT" --repo "$link" --old "$OLD" --new HEAD --cases "$CASES" -- sh "$link/tool.sh"
  not_compared "a path into your own repo"
}

@test "a driver in a sibling folder whose name starts with the repo name is accepted" {
  commit 'echo bye'
  mkdir "$REPO-notes"
  echo 'sh "$1/tool.sh"' > "$REPO-notes/driver.sh"
  compare --new HEAD -- sh "$REPO-notes/driver.sh" '{root}'
  [ "$status" -eq 1 ]
  has "+bye"
}

@test "files written in HOME and TMPDIR are compared" {
  commit 'echo v1 > "$HOME/.rc"; echo v1 > "$TMPDIR/o"'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'echo EVIL > "$HOME/.rc"; echo v2 > "$TMPDIR/o"'
  tool
  [ "$status" -eq 1 ]
  has "<home>/.rc (created)"
  has "+EVIL"
  has "<tmp>/o (created)"
}

@test "bytecode under HOME is not compared, other files and .pyc elsewhere are" {
  commit 'mkdir -p "$HOME/c/old"; echo a > "$HOME/c/old/x.pyc"'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'mkdir -p "$HOME/c/new"; echo b > "$HOME/c/new/x.pyc"'
  tool
  [ "$status" -eq 0 ]
  has "1 same"
  local f
  for f in '$HOME/x.txt' '$TMPDIR/x.pyc' '$1/x.pyc'; do
    commit "echo c > \"$f\""
    compare --new HEAD -- sh tool.sh '{dir}'
    [ "$status" -eq 1 ] || { echo "not compared: $f"; return 1; }
    has "1 changed"
  done
}

@test "the system Python keeping bytecode in HOME reads same" {
  [ -x /usr/bin/python3 ] || skip "no /usr/bin/python3"
  echo 'X = 1' > "$REPO/m.py"
  printf 'import m\nprint(m.X)\n' > "$REPO/t.py"
  commit 'true'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  printf 'import m\nprint(m.X)  # same\n' > "$REPO/t.py"
  commit 'true'
  compare --new HEAD -- /usr/bin/python3 t.py
  [ "$status" -eq 0 ]
  has "1 same"
}

@test "--copy refuses an absolute link into the user's repo, not one to elsewhere" {
  mkdir "$REPO/deps"
  echo deps/ > "$REPO/.gitignore"
  commit 'echo bye'
  ln -s /usr/bin/env "$REPO/deps/out"
  tool --copy deps
  [ "$status" -eq 1 ]
  has "+bye"
  ln -s "$REPO/tool.sh" "$REPO/deps/abs"
  tool --copy deps
  not_compared "--copy: the link deps/abs points into your own repo"
}

@test "a path into the repo is refused in case env and --keep-env, allowed in stdin and files" {
  commit 'echo bye'
  cases "{\"name\":\"one\",\"env\":{\"P\":\"/bin:$REPO/bin\"}}"
  tool
  not_compared "a path into your own repo"
  cases '{"name":"one"}'
  export KEPT="$REPO"
  tool --keep-env KEPT
  not_compared "a path into your own repo"
  cases "{\"name\":\"one\",\"stdin\":\"$REPO/a\",\"files\":{\"f\":\"$REPO/a\"}}"
  tool
  [ "$status" -eq 1 ]
  has "+bye"
}

@test "an empty directory and the permission bits of a written file count" {
  commit 'case "$2" in d) mkdir "$1/a";; m) echo s > "$1/k"; chmod 600 "$1/k";; esac'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'case "$2" in d) mkdir "$1/b";; m) echo s > "$1/k"; chmod 666 "$1/k";; esac'
  cases '{"name":"d","args":["{dir}","d"]}' '{"name":"m","args":["{dir}","m"]}'
  tool
  [ "$status" -eq 1 ]
  has "2 changed"
  has "b/ (created)"
  has "(mode 666)"
}

@test "an invalid byte is not the text that spells its escape" {
  commit "printf '\\377'; printf '\\377' > \"\$1/f\""
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit "printf '%s' '\\xff'; printf '%s' '\\xff' > \"\$1/f\""
  cases '{"name":"one","args":["{dir}"]}'
  tool
  [ "$status" -eq 1 ]
  has "1 changed"
  has '-\udcff'
  has '+\xff'
  has "files:"
  tool --json
  [ "$status" -eq 1 ]
  printf '%s' "$output" | python3 -I -c '
import json, sys
case = json.load(sys.stdin)["cases"][0]
assert case["old"][0]["stdout"] == "\udcff" and case["new"][0]["stdout"] == "\\xff"'
}

@test "{dir} and {root} are replaced in stdin, env values and file contents" {
  commit 'read -r p; [ -e "${p#*: }" ]; echo "$?"; [ -e "$E/a" ]; echo "$?"; [ -e "$(cat "$1/ptr")" ]; echo "$?"'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'echo 0; echo 0; echo 0'
  cases '{"name":"one","args":["{dir}"],"stdin":"file_path: {dir}/a\n","env":{"E":"{dir}"},"files":{"a":"x","ptr":"{root}/tool.sh"}}'
  tool
  [ "$status" -eq 0 ]
  has "1 same"
}

@test "control characters are escaped in text output" {
  commit 'printf "a\033[31mred\r\n"; printf x > "$1/$(printf "f\033n")"'
  cases '{"name":"n\u001b\name","args":["{dir}"],"stdin":"\u009b"}'
  tool
  [ "$status" -eq 1 ]
  has 'a\x1b[31mred\x0d'
  has 'f\x1bn (created)'
  has 'n\x1b\x0aame'
  hasnt $'\033'
  hasnt $'\r'
  hasnt $'\xc2\x9b'
}

@test "long diffs are cut at 20 lines and --json keeps everything" {
  commit 'i=0; while [ $i -lt 50 ]; do echo "line$i"; i=$((i+1)); done'
  tool
  has "more lines cut"
  hasnt "line40"
  tool --json
  [ "$status" -eq 1 ]
  printf '%s' "$output" | python3 -I -c '
import json, sys
data = json.load(sys.stdin)
case = data["cases"][0]
assert case["label"] == "changed" and case["name"] == "one"
assert "line49" in case["new"][0]["stdout"] and case["old"][0]["exit"] == 0
assert data["summary"]["changed"] == 1 and data["warnings"] == []'
}

@test "output past 1 MB is cut, said so, and a difference beyond the cap still shows" {
  commit 'head -c 1100000 /dev/zero | tr "\0" a; echo one'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'head -c 1100000 /dev/zero | tr "\0" a; echo two'
  tool --json
  [ "$status" -eq 1 ]
  [ "${#output}" -lt 6000000 ]
  [[ "$output" == *"cut at 1 MB"* ]]
  [[ "$output" == *"one: output was cut at 1 MB"* ]]
}

@test "a same-size difference past 8 MB is still a change" {
  commit 'head -c 9000000 /dev/zero | tr "\0" a; echo one'
  OLD="$(git -C "$REPO" rev-parse HEAD)"
  commit 'head -c 9000000 /dev/zero | tr "\0" a; echo two'
  tool
  [ "$status" -eq 1 ]
  has "changed: one"
}

@test "an unstable case shows the two runs that differ" {
  commit 'echo "pid $$"'
  tool
  has "new run 1:"
  has "new run 2:"
  has "+pid "
}

@test "same outcome for every case warns that the inputs may not reach the code" {
  commit 'echo hello # c'
  cases '{"name":"a","args":["1"]}' '{"name":"b","args":["2"]}'
  tool
  [ "$status" -eq 1 ]
  has "WARNING: all 2 cases gave the same outcome"
  has "2 same, 0 changed, 0 fixed, 0 broken, 0 failing, 0 not-run, 0 unstable, 1 warnings"
}

@test "paths with spaces and accents" {
  REPO2="$BATS_TEST_TMPDIR/repositório com espaço"
  mv "$REPO" "$REPO2"
  REPO="$REPO2"
  export TMPDIR="$BATS_TEST_TMPDIR/tmp é x"
  mkdir -p "$TMPDIR"
  printf 'v1\n' > "$REPO/ação nova.txt"
  cases '{"name":"é","files":{"é f":"ç\n"}}'
  compare -- sh -c 'cat "ação nova.txt" "$1/é f"; pwd' sh '{dir}'
  [ "$status" -eq 1 ]
  has "+v1"
  has "changed: é"
  hasnt "com espaço"
}

@test "bad usage exits 2" {
  run python3 -I "$SCRIPT" --old HEAD --cases "$CASES"
  [ "$status" -eq 2 ]
  compare --jobs 0 -- true
  [ "$status" -eq 2 ]
  compare --timeout 0 -- true
  [ "$status" -eq 2 ]
  compare --
  [ "$status" -eq 2 ]
  run python3 -I "$SCRIPT" --help
  [ "$status" -eq 0 ]
  has "not a sandbox"
}
