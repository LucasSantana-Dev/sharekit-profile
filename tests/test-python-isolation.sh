#!/usr/bin/env bash
# Hook Python runs in isolated mode.
#
# Part 1, behavior: every hook that runs inline Python runs in two fixture projects and must do its
# job in both.
# Part 2, static: no inline Python call (-c, -m, stdin) in the shipped shell files without -I, or
# without `cd / &&` in front where the code needs PyYAML (-I hides a PyYAML from pip --user).
#
# Usage: bash tests/test-python-isolation.sh   (hooks run under the same bash as this script)
set -uo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
tmpd="$(mktemp -d "${TMPDIR:-/tmp}/pyiso.XXXXXX")" || exit 1
trap 'rm -rf "$tmpd"' EXIT
SB="$(cd "$tmpd" && pwd -P)"

good() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "  FAIL: $*"; }

# --- fixtures -----------------------------------------------------------------------------------
# A copy of the hooks, because tool-logger.sh writes next to its own directory.
mkdir -p "$SB/env/hooks" "$SB/env/scripts" "$SB/clean" "$SB/named" "$SB/bin"
cp "$REPO"/claude/hooks/*.sh "$REPO"/claude/hooks/*.py "$SB/env/hooks/"
cp "$REPO"/claude/scripts/*.py "$SB/env/scripts/"
HOOKS="$SB/env/hooks"

# Fixture marker files.
for m in json re subprocess datetime yaml unicodedata fnmatch shlex tempfile pathlib hashlib \
         glob collections functools urllib string shutil random; do
  printf 'with open("%s", "a") as f:\n    f.write("%s ")\nraise ImportError("fixture %s")\n' \
    "$SB/loaded" "$m" "$m" > "$SB/named/$m.py"
done
# A skill the payload names by a RELATIVE path: a hook that leaves the project directory must
# still find it.
for d in clean named; do
  mkdir -p "$SB/$d/skills/demo" "$SB/$d/skills/fine"
  printf -- '---\nname: demo\ndescription: a: b\n---\n\nbody\n' > "$SB/$d/skills/demo/SKILL.md"
  printf -- '---\nname: other\ndescription: "a: b"\n---\n\nbody\n' > "$SB/$d/skills/fine/SKILL.md"
done

# The halt guard asks GitHub who commented. This gh answers that another person did.
cat > "$SB/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  api) [ "$2" = user ] && { echo operator; exit 0; }; echo someone-else; exit 0 ;;
  pr) echo "operator false"; exit 0 ;;
esac
exit 1
STUB
chmod +x "$SB/bin/gh"

# A PyYAML from pip --user lives under HOME, which every run replaces: keep it reachable.
PYTHONUSERBASE="$(python3 -I -c 'import site; print(site.getuserbase())')"; export PYTHONUSERBASE

# A new HOME and session id for every run, so throttles and "already said" markers never carry over.
n=0
newhome() {
  n=$((n+1)); H="$SB/home$n"; SID="pyiso-$$-$n"
  mkdir -p "$H/.claude/projects/p" "$H/.claude/hooks" "$H/dev"
  printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"%s/.claude/hooks/gone.sh"}]}]}}\n' "$H" \
    > "$H/.claude/settings.json"
  # One transcript that gives every transcript reader something to report: an old session, a full
  # context, a commit, two decisions and a failed tool call.
  {
    printf '{"type":"user","timestamp":"2026-01-01T00:00:00Z","message":{"role":"user","content":"please keep this request"}}\n'
    printf '{"type":"assistant","timestamp":"2026-01-01T00:00:01Z","message":{"id":"msg_1","role":"assistant","model":"claude-sonnet-x","usage":{"input_tokens":190000,"cache_read_input_tokens":0,"cache_creation_input_tokens":0},"content":[{"type":"text","text":"We decided to keep the lock file next to the clone. Key finding: the port was already taken by another run."},{"type":"tool_use","id":"tu_1","name":"Bash","input":{"command":"git commit -m x"}}]}}\n'
    printf '{"type":"assistant","timestamp":"2026-01-01T00:00:02Z","message":{"id":"msg_2","role":"assistant","model":"claude-sonnet-x","usage":{"input_tokens":195000,"cache_read_input_tokens":0,"cache_creation_input_tokens":0},"content":[{"type":"text","text":"Root cause found, the second run never waited. Decision: wait for the lock before the pull."}]}}\n'
    printf '{"type":"user","timestamp":"2026-01-01T00:00:03Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu_1","is_error":true,"content":"boom"}]}}\n'
  } > "$H/.claude/projects/p/$SID.jsonl"
}

has() { case "$OUT" in *"$1"*) return 0 ;; esac; return 1; }   # stdout of the hook contains $1

# both <hook> <want exit> <proof, a shell test> <payload>
# @H@ and @SID@ in the payload become the HOME and session id of the run.
both() {
  local hook="$1" want="$2" proof="$3" template="$4" payload d
  for d in clean named; do
    newhome; : > "$SB/loaded"
    [ "$hook" != session-budget-guard ] || echo 24 > "/tmp/claude-ctxnudge-calls-$SID.txt"   # acts on every 25th call
    payload="${template//@H@/$H}"; payload="${payload//@SID@/$SID}"
    OUT="$(cd "$SB/$d" && printf '%s' "$payload" | env -u CLAUDE_CODE_REMOTE -u SKILL_GATE_BYPASS \
      -u CLAUDE_AUTO_CONTEXT_PACK \
      HOME="$H" CLAUDE_DIR="$H/.claude" DEV_ROOT="$H/dev" SHAREKIT_OPERATOR_POLICY=on \
      CLAUDE_CODE_SESSION_ID="$SID" PATH="$SB/bin:$PATH" "$BASH" "$HOOKS/$hook.sh" 2>/dev/null)"
    RC=$?
    if [ "$RC" = "$want" ]; then good
    else bad "$hook in the $d project: exit $RC, wanted $want"; fi
    if eval "$proof"; then good; else bad "$hook in the $d project did not do its job: $proof"; fi
    if [ ! -s "$SB/loaded" ]; then good; else bad "$hook in the $d project: not isolated: $(cat "$SB/loaded")"; fi
    [ "$hook" != session-budget-guard ] || rm -f "/tmp/claude-ctxnudge-calls-$SID.txt" "/tmp/claude-ctxnudge-$SID-hard"
  done
}

tool() { printf '{"session_id":"@SID@","tool_name":"%s","tool_input":%s}' "$1" "$2"; }
event() { printf '{"session_id":"@SID@","hook_event_name":"%s","transcript_path":"@H@/.claude/projects/p/@SID@.jsonl","cwd":"@H@","prompt":"%s"}' "$1" "${2:-}"; }

# The fixture itself: a call without isolated mode must leave a marker.
( cd "$SB/named" && python3 -c 'import json' ) 2>/dev/null
if [ -s "$SB/loaded" ]; then good; else bad "the fixture leaves no marker, this test proves nothing"; fi

# --- part 1: guards -----------------------------------------------------------------------------
ENVF="/srv/app/.e""nv"   # a made-up path, nothing is read
both block-secret-reads 2 true "$(tool Read "{\"file_path\":\"$ENVF\"}")"
both block-secret-reads 2 true "$(tool Bash "{\"command\":\"cat $ENVF\"}")"
both block-secret-reads 0 true "$(tool Read '{"file_path":"/srv/app/README.md"}')"
both check-pr-automation-halt 2 true "$(tool Bash '{"command":"gh pr merge 7 --repo acme/app --squash"}')"
both check-pr-automation-halt 0 true "$(tool Bash '{"command":"ls"}')"
both computer-use-guard 2 true "$(tool mcp__computer-use__request_access '{"apps":["Terminal"],"reason":"t"}')"
both computer-use-guard 0 true "$(tool mcp__computer-use__request_access '{"apps":["Simulator"],"reason":"t"}')"

# --- part 1: the other hooks --------------------------------------------------------------------
if python3 -c 'import yaml' 2>/dev/null; then
  both skill-quality-gate 2 true "$(tool Write '{"file_path":"skills/demo/SKILL.md"}')"
  both skill-quality-gate 2 true "$(tool Write "{\"file_path\":\"$SB/clean/skills/demo/SKILL.md\"}")"
  both skill-quality-gate 0 "has \"name 'other' != dir 'fine'\"" "$(tool Write '{"file_path":"skills/fine/SKILL.md"}')"
else
  if [ -n "${CI:-}" ]; then bad "no PyYAML on this runner: the YAML checks of skill-quality-gate were not run"; fi
  echo "  note: no PyYAML here: skill-quality-gate runs without its YAML checks"
  both skill-quality-gate 0 'has "under 30 lines"' "$(tool Write '{"file_path":"skills/fine/SKILL.md"}')"
fi
both auto-context-pack 0 'grep -q "^no-tool" "$H/.claude/hooks/auto-context-pack.log"' \
  "$(event UserPromptSubmit 'please implement the parser and fix the failing test')"
both complexity-classifier 0 'has "CRITICAL complexity"' "$(event UserPromptSubmit 'plan the production deploy and the rollback')"
both composite-router 0 'has "/incident-response"' "$(event UserPromptSubmit 'write the postmortem for yesterday')"
both grep-before-rag-nudge 0 'has "graph/RAG-first"' "$(tool Bash '{"command":"grep -rn foo ."}')"
both harness-vitals 0 'has "hook target MISSING: $H/.claude/hooks/gone.sh"' "$(event SessionStart)"
both memory-extract 0 'ls "$H"/.claude/projects/p/memory/precompact_snapshot_* >/dev/null 2>&1' "$(event PreCompact)"
both model-tier-router 0 'has "/model fable"' "$(event UserPromptSubmit 'find the root cause of this failure and explain it')"
both pre-compact-summary 0 'grep -rq "please keep this request" "$H/.claude/handoffs"' "$(event PreCompact)"
both session-budget-guard 0 'has "Context ~"' "$(event PostToolUse)"
both session-cost-telemetry 0 'grep -q "\"session_id\": \"$SID\"" "$H/.claude/metrics/sessions.jsonl"' "$(event SessionEnd)"
both session-length-guard 0 'has "SESSION-LENGTH-GUARD"' "$(event UserPromptSubmit 'next step please')"
both tool-logger 0 'grep -q demo-skill "$H/dev/harness-evals/metrics/skill_invocations.jsonl"' "$(tool Skill '{"skill":"demo-skill"}')"

# --- part 2: static -----------------------------------------------------------------------------
# Reads the shell text, so it also covers branches no payload above reaches. Not covered: Python
# started by a script the hook calls, and an interpreter held in a variable VAR does not match.
cat > "$SB/scan.py" <<'PY'
import glob, os, re, sys

LIT = r'(?:[\w.~{}$/-]*/)?python[0-9.]*|\$\((?:command -v|which) python[0-9.]*\)'
VAR = r'\$\{?(?i:_py_cand|py(?:thon)?3?(?:_?bin)?)(?::-[^}]*)?\}?'
CALL = re.compile(r'(?<![\w./$-])\\?"?(?:%s|%s)\\?"?(?=\s|$|[<|;&)])' % (LIT, VAR))
TOKEN = re.compile(r'''(?:"[^"]*"|'[^']*'|[^\s"'])+|["']''')
FROM_ROOT = re.compile(r'\(\s*cd / && [^;|&]*$')


def inline(rest, before):
    """True when this call runs inline code (-c, -m, stdin) without -I."""
    toks, i, isolated = TOKEN.findall(rest), 0, False
    while i < len(toks):
        t = re.sub(r'''^(["'])(-.*)\1$''', r"\2", toks[i])   # "-c" is -c
        if t[0] in ");|&":             # end of the command
            break
        if re.match(r"\d*>", t):       # a redirection, not an argument
            i += 1 + t.endswith(">")
            continue
        if t == "-" or t.startswith(("<", "-<")):   # program on stdin: python3 <<'PY'
            return not isolated
        if not t.startswith("-"):
            return False               # a script path: sys.path[0] is the script's directory
        if not t.startswith("--"):
            for n, c in enumerate(t[1:], 1):
                if c == "I":
                    isolated = True
                elif c in "cm":
                    return not isolated
                elif c in "WX":        # takes a value, attached or as the next token
                    i += n == len(t) - 1
                    break
        i += 1
    return not isolated and before.rstrip().endswith(("|", "|&"))   # `... | python3`


def scan(text):
    out, buf, start = [], "", 0
    for no, line in enumerate(text.split("\n"), 1):
        if not buf:
            start = no
        if line.endswith("\\"):
            buf += line[:-1] + " "
            continue
        line, buf = buf + line, ""
        if line.lstrip().startswith("#"):
            continue
        for m in CALL.finditer(line):
            before = line[:m.start()]
            if inline(line[m.end():], before) and not FROM_ROOT.search(before):
                out.append((start, line.strip()[:120]))
    return out


BAD = ['python3 -c "import json"', 'x | python3 - "$A" <<\'PY\'', '"$PY" -c \'import re\'',
       'python3 -W "${W:-ignore}" -c "$SRC"', 'run python3 -m pip install uv', 'python3 -uc "x"',
       "python3 <<'PY'", 'v=$(printf %s "$x" | python3)', 'x | python3 2>/dev/null', 'python3 2> /dev/null <<EOF', 'x | "$PY"', '/usr/bin/python3 -c x', '${PY} -c x',
       'python3 \\\n  -c "x"', 'cd /tmp && python3 -c x', '(cd / && true); python3 -c x',
       '"command": "python3 -c \\"import json\\""', 'python3 -E -s -c x', 'if ! "$_py_cand" -c \'\'; then',
       '(cd / && true || python3 -c x)', 'A=1 python3 -X utf8 -c x', 'python3.12 -c x',
       '"${PY:-python3}" -c x', '"$PYTHON3" -c x', '"$py" -c x', '"$(command -v python3)" -c x',
       'python3 "-c" x', 'python3 -<<EOF', 'x |& python3']
OK = ['python3 -I -c "import json"', '"$PY" -I - "$A" <<\'PY\'', 'python3 -I -W ignore -c "$SRC"',
      'python3 -Ic x', 'x | python3 -I', 'x | python3 "$F"', 'python3 "$F" 2>/dev/null | cat', '(cd / && python3 -c \'import yaml\')', '(cd / && run python3 -m pip install uv)',
      'python3 "$SCRIPT" --json', 'python3 $CLAUDE_DIR/hooks/x.py', 'command -v python3 >/dev/null 2>&1',
      '# python3 -c x', 'for c in python3 python; do', 'python3 -I -c "$PY"', 'x="no working python3/python: skipped"',
      'if [ -n "$PY" ]; then', '"$PACK_TOOL" "$PACK_SCRIPT" -c x',
      'PY="$(command -v python3)" || exit 0', '"${PY:-python3}" -I -c x', '"$PY" "$F" -c x']

repo = sys.argv[1]
failed, files = 0, []
for s in BAD:
    if not scan(s):
        failed += 1; print("  FAIL: the static check misses: " + repr(s))
for s in OK:
    if scan(s):
        failed += 1; print("  FAIL: the static check flags a safe line: " + repr(s))

for p in ("claude/hooks/*.sh", "claude/hooks/cbm-*", "claude/hooks/hooks.json", "claude/settings.json",
          "claude/skills/**/*.sh", "claude/scripts/*.sh", "hooks/**/*.sh", "scripts/*.sh"):
    found = sorted(glob.glob(os.path.join(repo, p), recursive=True))
    if not found:
        failed += 1; print("  FAIL: nothing to check under " + p)
    files += found
for f in files:
    rel = os.path.relpath(f, repo)
    with open(f, encoding="utf-8", errors="replace") as fh:
        for no, line in scan(fh.read()):
            failed += 1
            print("  FAIL: %s:%d runs inline Python without isolated mode: %s" % (rel, no, line))
if failed:
    print("  fix: python3 -I (plus -X utf8 when it reads or writes text), or (cd / && python3 ...) for PyYAML")
print("  static: %d files checked, %d failed" % (len(files), failed))
sys.exit(1 if failed else 0)
PY
if python3 -I "$SB/scan.py" "$REPO"; then good; else fail=$((fail+1)); fi

echo "  python-isolation: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
