"""Feed only synthetic transcripts to the real session-length-guard hook.

Run: python3 tests/fixtures/session_length_guard_check.py claude/hooks/session-length-guard.sh
"""
import json
import os
import subprocess
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

hook = sys.argv[1]
home = tempfile.TemporaryDirectory()
path = Path(home.name) / "fixture.jsonl"

def run(turns, *, sid="test", remote=False, enforce=True, idle=0, prompt="continue", reset=False, defaults=False, ctx=65000,
        policy="on"):
    stamp = (datetime.now(timezone.utc) - timedelta(minutes=idle)).isoformat()
    rows = [{"type": "assistant", "timestamp": stamp,
             "message": {"id": f"msg_01_part_{i}", "usage": {"input_tokens": ctx}}}
            for i in range(turns)]
    rows.append({"type": "user", "timestamp": stamp,
                 "message": {"content": "compact_boundary", "id": "msg_user"}})
    if reset:
        rows = rows + [{"type": "system", "subtype": "compact_boundary"}] + rows[:1]
    with path.open("w") as f:
        for row in rows + rows[:1]:  # Repeated content block from one call.
            print(json.dumps(row), file=f)
    env = {"HOME": home.name, "PATH": os.environ["PATH"],
           "CLAUDE_CODE_REMOTE": str(remote).lower(),
           "SESSION_GUARD_ENFORCE": str(int(enforce)),
           "SHAREKIT_OPERATOR_POLICY": policy}
    if not defaults:
        env.update(SESSION_GUARD_TURNS_WARN="3", SESSION_GUARD_TURNS="4",
                   SESSION_GUARD_ORDER_EVERY="3")
    result = subprocess.run(["bash", hook], check=True, text=True, capture_output=True, env=env,
                            input=json.dumps({"session_id": sid, "transcript_path": str(path),
                                              "prompt": prompt}))
    assert not result.stderr, result.stderr
    return json.loads(result.stdout or "{}")

def warning(output):
    assert "decision" not in output, output
    info = output["hookSpecificOutput"]
    assert info["hookEventName"] == "UserPromptSubmit"
    assert output["systemMessage"]
    assert "msg_01_part" not in json.dumps(output)
    return info["additionalContext"]

def order(output):
    context = warning(output)
    assert "invoque a skill virar-sessao" in context, context
    assert "Mensagem pendente do dono" in context, context
    assert "/virar-sessao" in output["systemMessage"], output

assert not run(149, defaults=True, sid="default")
assert "/compact" in warning(run(150, defaults=True, sid="default"))
assert not run(199, defaults=True, sid="default")
order(run(200, defaults=True, sid="default"))
assert not run(249, defaults=True, sid="default")
order(run(250, defaults=True, sid="default"))
assert not run(2)
assert "/compact" in warning(run(3))
assert not run(3)
order(run(4))
assert not run(5)  # Already ordered: answered normally, no early warning either.
assert not run(6)
order(run(7))
assert not run(7, reset=True)
order(run(4))  # Compaction restarted the cycle.
assert "virar-sessao e siga" not in warning(run(4, sid="off", enforce=False))
small = warning(run(1, idle=70, sid="idle-small"))
assert "cache" in small and "virar-sessao e siga" not in small, small
mid = run(1, idle=70, ctx=240000, sid="idle-mid")
assert mid and "obrigat" not in json.dumps(mid, ensure_ascii=False)  # Only warns.
order(run(1, idle=70, ctx=260000, sid="idle-big"))
order(run(1, idle=70, ctx=260000, sid="idle-big"))  # A second idle gap.
order(run(195, defaults=True, idle=70, ctx=260000, sid="idle-late"))
assert not run(201, defaults=True, ctx=260000, sid="idle-late")  # The idle order starts the wait too.
order(run(245, defaults=True, ctx=260000, sid="idle-late"))
for i, prompt in enumerate(("/compact", "/virar-sessao", "quero virar sessão")):
    assert not run(4, prompt=prompt, idle=70, ctx=260000, sid=f"exempt-{i}")
assert not run(4, reset=True)
assert warning(run(3))  # New warning cycle after compaction.

for remote, enforce in ((True, True), (True, False), (False, False)):
    sid = f"mode-{remote}-{enforce}"
    def check(turns, **kwargs):
        return warning(run(turns, sid=sid, remote=remote, enforce=enforce, **kwargs))
    early = check(3)
    assert "trava" not in early and "bloqueada" not in early, early
    limit = check(4)
    assert ("message_coordinator" in limit) == enforce, limit
    assert "trava" not in limit and "bloqueada" not in limit, limit
    assert "cache" in check(1, idle=70)
assert not run(4, sid="policy-off", policy="off")  # Plugin-only installs never see this hook.
print("session-length-guard passed")
