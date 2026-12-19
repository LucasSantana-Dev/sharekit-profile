#!/usr/bin/env bash
# session-length-guard.sh - UserPromptSubmit hook. Warns when a session got
# expensive to keep: every request re-reads the whole context, and after an
# idle gap longer than the prompt-cache TTL (1h) the next request re-WRITES it.
#
# Measured 2026-09-29: 93% of usage came from sessions active 8h+, one session
# stayed open 7 days ($335). Measured 2026-12-19: 3.6B cache-read tokens in
# 48h, top sessions 800-1300 calls at ~290k context each; warnings alone did
# not change that, so the turn and idle checks now block (always exit 0).
#
# Per-session state (throttle) lives in ~/.claude/.session-guard/<session_id>.
# Thresholds (env overrides):
#   SESSION_GUARD_IDLE_MIN  (60)      idle minutes before the cache is cold
#   SESSION_GUARD_IDLE_CTX  (60000)   min context tokens for the idle warning
#   SESSION_GUARD_AGE_H     (8)       session age in hours
#   SESSION_GUARD_AGE_CTX   (100000)  min context tokens for the age warning
#   SESSION_GUARD_EVERY_MIN (120)     re-warn interval for the age warning
#   SESSION_GUARD_TURNS     (200)     model calls since the last compaction: block
#   SESSION_GUARD_TURNS_WARN (150)    warn once before the block
#   SESSION_GUARD_ENFORCE   (1)       0 turns both blocks back into warnings
#
# Enforcing (default): past SESSION_GUARD_TURNS calls since the last compaction,
# or after an idle gap past the cache TTL with a big context, the prompt is
# BLOCKED until the operator runs /virar-sessao (knowledge-loop + handoff + new
# session) or /compact. Prompts starting with "/" or asking to "virar sessão"
# are never blocked. In cloud project threads (CLAUDE_CODE_REMOTE=true) nothing
# is blocked, since a blocked wake stalls the thread unseen: past the turn
# limit the model is ordered to hand off and ask for a fresh thread instead.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/py-resolve.sh" 2>/dev/null || PY=""
[ -n "$PY" ] || exit 0
. "$(dirname "${BASH_SOURCE[0]}")/policy-mode.sh" 2>/dev/null || SHAREKIT_POLICY=default
[ "$SHAREKIT_POLICY" = operator ] || exit 0   # operator-policy hook (policy-mode.sh)

IFS= read -r -d '' GUARD_SRC <<'PY' || true
import json, os, re, sys, time
from datetime import datetime

try:
    hook = json.load(sys.stdin)
except Exception:
    sys.exit(0)
sid = str(hook.get("session_id") or "")
path = hook.get("transcript_path") or ""
if not sid or not path or not os.path.isfile(path):
    sys.exit(0)

env = os.environ.get
IDLE_MIN = float(env("SESSION_GUARD_IDLE_MIN", "60"))
IDLE_CTX = int(env("SESSION_GUARD_IDLE_CTX", "60000"))
AGE_H = float(env("SESSION_GUARD_AGE_H", "8"))
AGE_CTX = int(env("SESSION_GUARD_AGE_CTX", "100000"))
EVERY_MIN = float(env("SESSION_GUARD_EVERY_MIN", "120"))
TURNS = int(env("SESSION_GUARD_TURNS", "200"))
TURNS_WARN = int(env("SESSION_GUARD_TURNS_WARN", "150"))
ENFORCE = env("SESSION_GUARD_ENFORCE", "1") != "0"
REMOTE = env("CLAUDE_CODE_REMOTE", "") == "true"
prompt = str(hook.get("prompt") or "")

def ts(entry):
    t = entry.get("timestamp")
    if not t:
        return None
    try:
        return datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None

def entries(chunk):
    for line in chunk.splitlines():
        try:
            yield json.loads(line)
        except ValueError:
            continue

first = None
with open(path, "rb") as f:
    for e in entries(f.read(65536).decode("utf-8", "replace")):
        first = ts(e)
        if first:
            break
    f.seek(0, 2)
    size = f.tell()
    f.seek(max(0, size - 524288))
    tail = f.read().decode("utf-8", "replace")

last, ctx = None, 0
for e in entries(tail):
    t = ts(e)
    if t and e.get("type") in ("user", "assistant"):
        last = t
    u = (e.get("message") or {}).get("usage") if e.get("type") == "assistant" else None
    if u:
        ctx = (u.get("input_tokens", 0) + u.get("cache_read_input_tokens", 0)
               + u.get("cache_creation_input_tokens", 0))
if not first or not last or not ctx:
    sys.exit(0)

with open(path, "rb") as f:
    data = f.read()
cut = data.rfind(b'"compact_boundary"')
turns = len(set(re.findall(rb'"id":"(msg_[A-Za-z0-9]+)"', data[max(cut, 0):])))
del data

now = time.time()
idle_min = (now - last) / 60
age_h = (now - first) / 3600
k = ctx // 1000

state_dir = os.path.expanduser("~/.claude/.session-guard")
os.makedirs(state_dir, exist_ok=True)
for name in os.listdir(state_dir):
    p = os.path.join(state_dir, name)
    try:
        if now - os.path.getmtime(p) > 7 * 86400:
            os.remove(p)
    except OSError:
        pass
state = os.path.join(state_dir, "".join(c for c in sid if c.isalnum() or c in "-_"))
try:
    last_warn = float(open(state).read().strip() or 0)
except (OSError, ValueError):
    last_warn = 0.0

turn_state = state + ".turns"
try:
    last_turns = int(open(turn_state).read().strip() or 0)
except (OSError, ValueError):
    last_turns = 0
if last_turns > turns:
    last_turns = 0

p0 = prompt.lstrip().lower()
exempt = p0.startswith("/") or "virar sess" in p0 or "virar-sess" in p0
if REMOTE and ENFORCE and turns >= TURNS:
    # Cloud project threads: a blocked wake would stall the thread with nobody
    # seeing the reason, so the model is ordered to turn the thread over instead.
    order = (f"SESSION-LENGTH-GUARD (obrigatório): este thread tem {turns} rodadas desde o "
             f"último resumo e {k}k de contexto relido a cada turno. Responda ao pedido só se "
             f"couber em poucas chamadas; em seguida vire a sessão: rode o knowledge-loop "
             f"(checkpoint) na memória do projeto, escreva o handoff em "
             f"/mnt/project-files/handoffs/<data>-<assunto>.md, peça ao coordenador com "
             f"message_coordinator uma thread nova que retome esse handoff, avise a pessoa em "
             f"uma linha e não comece trabalho novo aqui.")
    print(json.dumps({"systemMessage": "⛔ " + order.split(": ", 1)[1], "hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit", "additionalContext": order}}, ensure_ascii=False))
    sys.exit(0)

block = None
if ENFORCE and not REMOTE and not exempt:
    if turns >= TURNS:
        block = (f"Sessão travada: {turns} rodadas desde o último resumo, com {k}k de contexto "
                 f"relido a cada turno. Rode /virar-sessao (knowledge-loop, handoff e sessão "
                 f"nova que retoma sozinha). Só para compactar aqui: /compact.")
    elif idle_min >= IDLE_MIN and ctx >= IDLE_CTX:
        block = (f"Sessão travada: parada há {idle_min / 60:.1f}h com {k}k de contexto, o cache "
                 f"expirou e esta mensagem reescreveria tudo. Rode /virar-sessao (knowledge-loop, "
                 f"handoff e sessão nova). Só para compactar aqui: /compact.")
if block:
    print(json.dumps({"decision": "block", "reason": "⛔ " + block}, ensure_ascii=False))
    sys.exit(0)

msg = None
if TURNS_WARN <= turns < TURNS and last_turns < TURNS_WARN:
    msg = (f"Sessão com {turns} rodadas desde o último resumo e {k}k de contexto. Em "
           f"{TURNS} ela trava até /compact: feche o assunto ou compacte agora.")
    try:
        with open(turn_state, "w") as fh:
            fh.write(str(turns))
    except OSError:
        pass
elif not ENFORCE and not REMOTE and idle_min >= IDLE_MIN and ctx >= IDLE_CTX:
    msg = (f"Sessão parada há {idle_min / 60:.1f}h com {k}k de contexto: o cache expirou "
           f"e esta resposta reescreve os {k}k inteiros. Mais barato: handoff + sessão nova.")
elif age_h >= AGE_H and ctx >= AGE_CTX and (now - last_warn) / 60 >= EVERY_MIN:
    msg = (f"Sessão aberta há {age_h:.0f}h com {k}k de contexto: cada turno relê tudo. "
           f"Mais barato: handoff + sessão nova.")
if not msg:
    sys.exit(0)
try:
    with open(state, "w") as fh:
        fh.write(str(now))
except OSError:
    pass
print(json.dumps({
    "systemMessage": "⏱ " + msg,
    "hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit",
        "additionalContext": (
            "SESSION-LENGTH-GUARD: " + msg + " Atenda o pedido normalmente; se ele "
            "abre trabalho novo, ofereça em uma linha escrever o handoff e seguir em "
            "sessão nova. Não repita o aviso."),
    },
}, ensure_ascii=False))
PY
"$PY" -c "$GUARD_SRC"
exit 0
