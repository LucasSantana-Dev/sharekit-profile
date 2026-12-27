#!/usr/bin/env bash
# shellcheck source=py-resolve.sh
. "$(dirname "${BASH_SOURCE[0]}")/py-resolve.sh" 2>/dev/null || PY=""
[ -n "$PY" ] || exit 0
# auto-context-pack.sh — injects RAG-packed context into UserPromptSubmit
#
# Exit paths (all logged for kill-gate measurement):
#   off          — env var CLAUDE_AUTO_CONTEXT_PACK=off
#   short        — prompt <24 chars (chitchat, slash commands)
#   long-workflow — agentic skill prompt (parallel-phases etc.)
#   no-match     — regex didn't match coding-intent keywords
#   no-tool      — RAG venv or selected context pack package missing
#   repo-mode-unknown — explicit package route could not establish solo mode
#   timeout      — pack.py failed, ran past 20s, or returned empty
#   oversize     — output exceeded 3500 bytes (discarded)
#   graph        — graphify knowledge-graph context injected (RAG skipped)
#   graph-miss   — graph exists but query empty/oversize; fell through to RAG
#   green        — context pack injected
set -euo pipefail

# `timeout` is absent on stock macOS: use gtimeout, else a python3 stdlib shim, else no limit.
if ! command -v timeout >/dev/null 2>&1; then
  if command -v gtimeout >/dev/null 2>&1; then
    timeout() { gtimeout "$@"; }
  elif [ -n "$PY" ]; then
    timeout() {
      "$PY" -I -c 'import subprocess, sys
try:
    sys.exit(subprocess.run(sys.argv[2:], timeout=float(sys.argv[1])).returncode)
except subprocess.TimeoutExpired:
    sys.exit(124)
except OSError:
    sys.exit(127)' "$@"
    }
  else
    timeout() { shift; "$@"; }
  fi
fi
LOG=~/.claude/hooks/auto-context-pack.log
mkdir -p "$(dirname "$LOG")" 2>/dev/null || LOG=/dev/null
TS=$(date -u +%FT%TZ)

# Env-var kill switch (per-shell disable)
if [ "${CLAUDE_AUTO_CONTEXT_PACK:-on}" = "off" ]; then
  echo "off $TS env-disabled" >> "$LOG"
  exit 0
fi

INPUT=$(cat 2>/dev/null || true)
PROMPT=$("$PY" -I -X utf8 -c 'import json,sys
try:
 d=json.loads(sys.stdin.read() or "{}")
 print(d.get("prompt") or d.get("user_prompt") or "")
except Exception:
 print("")' <<< "$INPUT")

if [ ${#PROMPT} -lt 24 ]; then
  echo "short $TS prompt-len=${#PROMPT}" >> "$LOG"
  exit 0
fi

# Skip for long-running agentic workflows that produce their own context.
# These eat the per-turn budget faster than the pack can help.
LONG_WORKFLOW='^[[:space:]]*/?(parallel-phases|orchestrate|loop|dispatch|scope-and-execute|backlog|three-man-team|subagent-driven-development)\b'
if printf '%s' "$PROMPT" | grep -qiE "$LONG_WORKFLOW"; then
  echo "long-workflow $TS prompt-len=${#PROMPT}" >> "$LOG"
  exit 0
fi

# Coding-intent regex. Conservative — every match costs up to 20s latency.
# Widened 2026-05-13: + optimize|audit|analyze|build|trace|verify|harden|wire
TRIGGER='implement|refactor|fix|debug|investigate|replace|migrate|review|ship|plan|design|optimize|audit|analyze|build|trace|verify|harden|wire'
if ! printf '%s' "$PROMPT" | grep -qiE "$TRIGGER"; then
  echo "no-match $TS prompt-len=${#PROMPT}" >> "$LOG"
  exit 0
fi

# Graph-first: if the project has a graphify knowledge graph, answer from it.
# A BFS graph query is budget-capped and structural — cheaper and more precise
# than the RAG pack for codebase questions. Falls through to RAG on any miss.
CWD=$("$PY" -I -X utf8 -c 'import json,os,sys

def event_cwd(value):
 # Never borrow the hook process cwd for an unbound event. Reject non-string
 # input and control characters before passing a path through shell stdout.
 if not isinstance(value, str) or not value or any(c in value for c in ("\x00", "\r", "\n")):
  return ""
 if os.name == "nt":
  # Native Windows payloads use backslashes. Git Bash accepts drive-rooted
  # and UNC paths with forward slashes, but a single backslash is drive-relative.
  if value.startswith("\\") and not value.startswith("\\\\"):
   return ""
  value = value.replace("\\", "/")
  if len(value) >= 3 and value[0] in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz" and value[1:3] == ":/":
   return value
 return value if value.startswith("/") else ""

try:
 d=json.loads(sys.stdin.read() or "{}")
 raw=d.get("cwd")
 print(event_cwd(raw) if os.environ.get("SQLRECALL_PACK_PYTHON") else (raw or ""))
except Exception:
 print("")' <<< "$INPUT")
if [ -z "${SQLRECALL_PACK_PYTHON:-}" ] && [ -z "$CWD" ]; then CWD="$PWD"; fi

# Cooperative-mode guard (standards/cooperative-mode.md): the RAG pack contains
# personal-vault content (memory/plans/handoffs). In team repos, allow only the
# repo-local graph context (handled above); skip the pack entirely.
if [ -n "${SQLRECALL_PACK_PYTHON:-}" ]; then
  # Resolve the same physical directory for verification and execution; do not
  # follow a relative or symlinked cwd a second time after classification.
  if [ -z "$CWD" ] || ! CWD=$(cd "$CWD" 2>/dev/null && pwd -P); then
    echo "repo-mode-unknown $TS prompt-len=${#PROMPT} invalid-event-cwd" >> "$LOG"
    exit 0
  fi
  # Require the strict reply from the classifier, not a legacy solo reply
  # which can also mean that Git or the remote lookup failed.
  # Use the classifier shipped beside this hook, including in a standalone plugin.
  classifier="$(dirname "${BASH_SOURCE[0]}")/../scripts/repo-mode.sh"
  if ! REPO_MODE=$("$classifier" "$CWD" --strict 2>/dev/null); then
    REPO_MODE=""
  fi
  case "$REPO_MODE" in
    verified:solo) ;;
    verified:cooperative|cooperative) echo "coop-skip $TS prompt-len=${#PROMPT}" >> "$LOG"; exit 0 ;;
    *) echo "repo-mode-unknown $TS prompt-len=${#PROMPT}" >> "$LOG"; exit 0 ;;
  esac
else
  if [ "$("$HOME/.claude/scripts/repo-mode.sh" "$CWD" 2>/dev/null || echo solo)" = "cooperative" ]; then
    echo "coop-skip $TS prompt-len=${#PROMPT}" >> "$LOG"
    exit 0
  fi
fi

if [ -f "$CWD/graphify-out/graph.json" ] && command -v graphify &>/dev/null; then
  GRAPH_OUT=$(cd "$CWD" && timeout 15 graphify query "$PROMPT" --budget 500 2>/dev/null || true)
  if [ -n "$GRAPH_OUT" ] && [ ${#GRAPH_OUT} -le 3500 ]; then
    echo "graph $TS prompt-len=${#PROMPT} graph-bytes=${#GRAPH_OUT}" >> "$LOG"
    printf '# Knowledge graph context (graphify — cite source_location when using)\n%s\n' "$GRAPH_OUT"
    exit 0
  fi
  echo "graph-miss $TS prompt-len=${#PROMPT} graph-bytes=${#GRAPH_OUT}" >> "$LOG"
fi

# Length gate (added 2026-09-26, log-justified: auto-context-pack.log, 3712 fires).
# Every successful inject (49 "green" fires) had prompt-len <= 679; zero exceeded it.
# Prompts over 2000 chars never once produced a green fire, but account for 152/251
# timeouts (each up to a 20s stall) and 86/120 oversize discards. Skip the pack.py
# call entirely past this length: cuts most wasted timeout latency and oversize
# compute with zero effect on the ~10% inject rate (graph/graph-miss path above is
# unaffected — graph queries succeed at prompt-len up to ~24K).
if [ ${#PROMPT} -gt 2000 ]; then
  echo "too-long $TS prompt-len=${#PROMPT}" >> "$LOG"
  exit 0
fi

# Budget reduced 2026-05-15: 1800 -> 800 to stop autocompact thrash.
# Hard cap on output bytes — discard if pack returns oversize.
if [ -n "${SQLRECALL_PACK_PYTHON:-}" ]; then
  # LoreKite ships pack.py as a Python module, not a console script. Use only
  # the explicitly selected installed distribution, never an unrelated module
  # named pack from the working tree or another Python environment.
  PACK_TOOL="$SQLRECALL_PACK_PYTHON"
  case "$PACK_TOOL" in
    /*|[A-Za-z]:/*) ;;
    *) echo "no-tool $TS sqlrecall-python-not-absolute" >> "$LOG"; exit 0 ;;
  esac
  if [ ! -x "$PACK_TOOL" ]; then
    echo "no-tool $TS sqlrecall-python-missing" >> "$LOG"
    exit 0
  fi
  # Client-layer selection in LoreKite comes from the actual process cwd. The
  # --cwd flag is also used for repo search. Do not pass --diff in this new
  # route: the pack module can read unmatched explicit files outside its index.
  if OUTPUT=$(cd "$CWD" 2>/dev/null && timeout 20 "$PACK_TOOL" -I -X utf8 -c '
import os
import runpy
from importlib.metadata import distributions

# These packages share pack.py. A RECORD cannot tell which one wrote it last.
owners = [(name, dist) for name in ("lorekite", "sqlrecall", "shelfmark-rag")
          for dist in distributions(name=name)]
if len(owners) != 1:
    raise SystemExit(127)
name, dist = owners[0]
try:
    metadata = dist.metadata
    files = dist.files
except (OSError, ValueError):
    raise SystemExit(127)
if (name == "shelfmark-rag" or not metadata or
        metadata.get("Name", "").lower() != name or not metadata.get("Version")):
    raise SystemExit(127)
entry = next((f for f in files or () if f.as_posix() == "pack.py"), None)
if entry is None:
    raise SystemExit(127)
path = dist.locate_file(entry)
if not os.path.isfile(path):
    raise SystemExit(127)
runpy.run_path(os.fspath(path), run_name="__main__")
' "$PROMPT" --budget 800 --cwd "$PWD" 2>/dev/null); then
    :
  else
    pack_status=$?
    if [ "$pack_status" -eq 127 ]; then
      echo "no-tool $TS sqlrecall-pack-not-installed" >> "$LOG"
    else
      echo "timeout $TS prompt-len=${#PROMPT} pack-status=$pack_status" >> "$LOG"
    fi
    exit 0
  fi
else
  PACK_TOOL="${DEV_ROOT:-$HOME/dev}/rag-index/venv/bin/python"
  PACK_SCRIPT="${DEV_ROOT:-$HOME/dev}/rag-index/pack.py"
  if [ ! -x "$PACK_TOOL" ] || [ ! -f "$PACK_SCRIPT" ]; then
    echo "no-tool $TS" >> "$LOG"
    exit 0
  fi
  OUTPUT=$(timeout 20 "$PACK_TOOL" "$PACK_SCRIPT" "$PROMPT" --budget 800 --diff 2>/dev/null || true)
fi
if [ -z "$OUTPUT" ]; then
  echo "timeout $TS prompt-len=${#PROMPT}" >> "$LOG"
  exit 0
fi
PACK_SIZE=${#OUTPUT}
if [ -n "${SQLRECALL_PACK_PYTHON:-}" ]; then
  # Count actual emitted UTF-8 bytes, including the final newline, instead of
  # locale-dependent shell character length. Leave legacy accounting unchanged.
  PACK_SIZE=$(printf '%s\n' "$OUTPUT" | wc -c | tr -d '[:space:]')
fi
if [ "$PACK_SIZE" -gt 3500 ]; then
  echo "oversize $TS prompt-len=${#PROMPT} pack-bytes=$PACK_SIZE (discarded)" >> "$LOG"
  exit 0
fi

echo "green $TS prompt-len=${#PROMPT} pack-bytes=$PACK_SIZE" >> "$LOG"
printf '%s\n' "$OUTPUT"
