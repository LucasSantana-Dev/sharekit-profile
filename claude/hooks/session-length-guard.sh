#!/usr/bin/env bash
# session-length-guard.sh - UserPromptSubmit hook. Warns when a session got
# expensive to keep: every request re-reads the whole context, and after an
# idle gap longer than the prompt-cache TTL (1h) the next request re-WRITES it.
#
# Measured 2026-09-29: 93% of usage came from sessions active 8h+, one session
# stayed open 7 days ($335). Measured 2026-12-19: 3.6B cache-read tokens in
# 48h, top sessions 800-1300 calls at ~290k context each; warnings alone did
# not change that, so the turn and idle checks act on their own (always exit 0).
#
# Per-session state (throttle) lives in ~/.claude/.session-guard/<session_id>.
# Thresholds (env overrides):
#   SESSION_GUARD_IDLE_MIN  (60)      idle minutes before the cache is cold
#   SESSION_GUARD_IDLE_CTX  (60000)   min context tokens for the idle warning
#   SESSION_GUARD_AGE_H     (8)       session age in hours
#   SESSION_GUARD_AGE_CTX   (100000)  min context tokens for the age warning
#   SESSION_GUARD_EVERY_MIN (120)     re-warn interval for the age warning
#   SESSION_GUARD_TURNS     (200)     model calls since the last compaction: /virar-sessao
#   SESSION_GUARD_TURNS_WARN (150)    warn once before the limit
#   SESSION_GUARD_ENFORCE   (1)       0 turns both orders back into warnings
#   SESSION_GUARD_ORDER_EVERY (50)    model calls before the turn order repeats
#   SESSION_GUARD_IDLE_ORDER_CTX (250000) min context tokens for the idle order
#
# Enforcing (default): past SESSION_GUARD_TURNS calls since the last compaction,
# or after an idle gap past the cache TTL with SESSION_GUARD_IDLE_ORDER_CTX of
# context (below that the idle gap only warns: measured 2026-12-29, one order costs
# about $1.90 plus a new 134k start, so it only pays on a large context), the
# prompt goes through and the model is ordered to run the virar-sessao skill
# first (owner decision, 2026-12-24: run it instead of stopping the session).
# The pending message is carried in the handoff and answered after the clear.
# After any order the turn order waits SESSION_GUARD_ORDER_EVERY more calls, so
# a refused or undone clear does not swallow every later message; each idle gap
# is its own event. Prompts starting with "/" or asking to "virar sessão" get no
# order. In cloud project threads (CLAUDE_CODE_REMOTE=true), past the turn limit
# the model is ordered to hand off and ask for a fresh thread instead.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/py-resolve.sh" 2>/dev/null || PY=""
[ -n "$PY" ] || exit 0
. "$(dirname "${BASH_SOURCE[0]}")/policy-mode.sh" 2>/dev/null || SHAREKIT_POLICY=default
[ "$SHAREKIT_POLICY" = operator ] || exit 0   # operator-policy hook (policy-mode.sh)

IFS= read -r -d '' GUARD_SRC <<'PY' || true
import json, os, sys, time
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
ORDER_EVERY = int(env("SESSION_GUARD_ORDER_EVERY", "50"))
IDLE_ORDER_CTX = int(env("SESSION_GUARD_IDLE_ORDER_CTX", "250000"))
REMOTE = env("CLAUDE_CODE_REMOTE", "") == "true"
prompt = str(hook.get("prompt") or "")

def ts(entry):
    t = entry.get("timestamp")
    if not isinstance(t, str):
        return None
    try:
        return datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None

# Count only assistant messages, irrespective of JSON spacing or repeated
# content blocks. Keep IDs for this cycle, never the entire transcript.
first = last = None
ctx = 0
calls = set()
with open(path, "rb") as f:
    for line in f:
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if not isinstance(entry, dict):
            continue
        kind = entry.get("type")
        first = first or ts(entry)
        if kind == "system" and entry.get("subtype") == "compact_boundary":
            calls.clear()
            ctx = 0
        if kind not in ("user", "assistant"):
            continue
        last = ts(entry) or last
        message = entry.get("message")
        if kind != "assistant" or not isinstance(message, dict):
            continue
        mid = message.get("id")
        if isinstance(mid, str) and mid.startswith("msg_"):
            calls.add(mid)
        usage = message.get("usage")
        if usage:
            ctx = (usage.get("input_tokens", 0) + usage.get("cache_read_input_tokens", 0)
                   + usage.get("cache_creation_input_tokens", 0))
if not first or not last or not ctx:
    sys.exit(0)
turns = len(calls)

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
    try:
        os.remove(turn_state)
    except OSError:
        pass

order_state = state + ".order"
try:
    last_order = int(open(order_state).read().strip() or 0)
except (OSError, ValueError):
    last_order = 0
if last_order > turns:
    last_order = 0
    try:
        os.remove(order_state)
    except OSError:
        pass

def emit(system, context):
    print(json.dumps({"systemMessage": system, "hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit", "additionalContext": context}}, ensure_ascii=False))
    sys.exit(0)

p0 = prompt.lstrip().lower()
exempt = p0.startswith("/") or "virar sess" in p0 or "virar-sess" in p0
if exempt:
    sys.exit(0)
if REMOTE and ENFORCE and turns >= TURNS:
    # Cloud project threads cannot clear themselves: the model is ordered to
    # turn the thread over instead.
    order = (f"SESSION-LENGTH-GUARD (obrigatório): este thread tem {turns} rodadas desde o "
             f"último resumo e {k}k de contexto relido a cada turno. Responda ao pedido só se "
             f"couber em poucas chamadas; em seguida vire a sessão: rode o knowledge-loop "
             f"(checkpoint) na memória do projeto, escreva o handoff em "
             f"/mnt/project-files/handoffs/<data>-<assunto>.md, peça ao coordenador com "
             f"message_coordinator uma thread nova que retome esse handoff, avise a pessoa em "
             f"uma linha e não comece trabalho novo aqui.")
    emit("⛔ " + order.split(": ", 1)[1], order)

over = ENFORCE and not REMOTE and turns >= TURNS
reason = None
if ENFORCE and not REMOTE:
    if over and (not last_order or turns - last_order >= ORDER_EVERY):
        reason = f"Sessão com {turns} rodadas desde o último resumo e {k}k de contexto"
    elif idle_min >= IDLE_MIN and ctx >= IDLE_ORDER_CTX:
        reason = f"Sessão parada há {idle_min / 60:.1f}h com {k}k de contexto"
if reason:
    try:
        with open(order_state, "w") as fh:
            fh.write(str(turns))
    except OSError:
        pass
    order = (f"SESSION-LENGTH-GUARD (obrigatório, decisão do dono): {reason}. Antes de qualquer "
             f"outra coisa, invoque a skill virar-sessao e siga até o fim: knowledge-loop, "
             f"handoff, limpar esta sessão e retomar nela. Não responda nem execute esta mensagem "
             f"aqui: copie-a palavra por palavra no handoff, na seção \"## Mensagem pendente do "
             f"dono\", junto com a pergunta que ela responde, se houver, para ser respondida logo depois "
             f"da limpeza. Só responda antes se ela trouxer anexo sem caminho no disco. Se ela for "
             f"aviso automático ou relatório de agente, registre só o resultado no handoff. Se o /virar-sessao já "
             f"estiver em andamento, continue de onde parou. Se a mensagem pedir "
             f"para não virar a sessão, obedeça e responda normalmente.")
    emit(f"⏱ {reason}. Vou rodar o /virar-sessao agora. Sua mensagem não se "
         f"perde, e no fim eu digo como retomar.",
         order)

msg = None
if not over and (last_turns < TURNS <= turns or
                 last_turns < TURNS_WARN <= turns < TURNS):
    msg = f"Sessão com {turns} rodadas desde o último resumo e {k}k de contexto. "
    if not ENFORCE:
        msg += "Considere compactar ou seguir em uma sessão nova."
    elif REMOTE:
        msg += f"Prepare o handoff para uma nova thread ao atingir {TURNS} rodadas."
    else:
        msg += f"Em {TURNS} rodadas eu rodo o /virar-sessao sozinho; /compact zera a contagem."
if msg:
    try:
        with open(turn_state, "w") as fh:
            fh.write(str(turns))
    except OSError:
        pass
elif idle_min >= IDLE_MIN and ctx >= IDLE_CTX:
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
emit("⏱ " + msg,
     "SESSION-LENGTH-GUARD: " + msg + " Atenda o pedido normalmente; se ele "
     "abre trabalho novo, ofereça em uma linha escrever o handoff e seguir em "
     "sessão nova. Não repita o aviso.")
PY
"$PY" -I -X utf8 -c "$GUARD_SRC"
exit 0
