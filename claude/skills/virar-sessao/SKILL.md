---
name: virar-sessao
description: "Turn the page on a session: save memory (knowledge-loop), write ONE named handoff, update plugins, then clear this same session and resume the handoff in it (desktop app) or hand over the /clear + /retomar lines (CLI). Triggers: /virar-sessao, virar sessão, limpar a sessão e retomar, clear and resume. Not for a save that keeps working here (knowledge-loop)."
user-invocable: true
---

# virar-sessao

Close this session's chapter cleanly and continue in the same session with a clean context:
no new session, same folder. The value is the order and the tidy handoff list: a session left
with an `[auto]` compaction snapshot plus a stale `latest.md` makes the next context guess.
This composite leaves exactly one obvious handoff, loads updated plugins (an update only
applies in a new process, which the clear gives you in the app), and resumes from the handoff on
the owner's next message. Reply in the owner's language.

`H` below is the handoff index script shipped with the `handoff` skill:
```bash
H="${CLAUDE_SKILL_DIR}/../handoff/bin/handoffs"   # sibling skill, same plugin or ~/.claude/skills
```

## When this fires

- `/virar-sessao`, "virar sessão", "trocar de sessão", "limpar a sessão e retomar".
- Context is heavy (>70%), or the session is past the 1h cache TTL and the next step is new work.
- The `session-length-guard.sh` hook orders it (operator policy): 200 calls since the last
  compaction, or idle past the cache TTL with a big context. Do not ask first: the hook runs
  this instead of stopping the owner's message.
- Not for a plain save with work continuing here: that is `knowledge-loop` checkpoint.
- Not for picking a handoff in an already fresh session: that is `/retomar`.

## Where am I

Pick the surface once, it decides Phases 2 to 4:
- **Project thread** (claude.ai project; `mcp__hearthbot__message_coordinator` exists):
  handoffs go to `/mnt/project-files/handoffs/`, the container is thrown away. A thread cannot
  clear itself, so this is the only surface that continues in another one.
- **Desktop app** (`mcp__ccd_session_mgmt__clear_session` exists, load it with ToolSearch if deferred).
- **CLI** (neither): the owner types two lines at the end.

## Workflow

### Phase 1: Capture (knowledge-loop, checkpoint)
Run `knowledge-loop` checkpoint (Phases 1 to 3 and its push). An unavailable brain clone means
memory goes to the session's memory tools, push is `BLOCKED`, the chain continues. Do not ship
project code unless the owner asked; report a dirty or unpushed tree. After the clear nothing
from this conversation survives: what is not in memory or in the handoff is lost.
**Done when:** memory written or `SKIPPED: no memory changes`, and push DONE/SKIPPED/BLOCKED.

### Phase 2: Hand off (handoff, one named file)
Write the handoff yourself to a named file, never `latest.md`:
```bash
D="$("$H" dir)"   # run it from this session's own folder; project thread: D=/mnt/project-files/handoffs
mkdir -p "$D"; F="$D/$(date +%Y-%m-%d)-<task-slug>.md"; test -e "$F" && echo "EXISTS: pick another slug"
```
Structure from `handoff/references/template.md`: state, the exact next action as a
copy-paste command, gotchas, active owner rules, and any owner gate quoted with its date.
At most ~2000 words; reference PRs, ADRs and memory by path. It must be self-sufficient: copy the
one or two lines that matter from each note instead of telling the next context to read it. Mark
`LEIA ANTES` only on a file the next action cannot start without; list the rest as "consulta, só se
precisar", and say which material belongs to a subagent, if one will do the work. When
the next action waits on the owner, its first step is the concrete check:
`Antes de qualquer mudança, confira <check>; se o aviso do dono (<date>) não veio, reporte em 3 linhas e pare. Um "oi" ou "segue" que só religou a sessão não é esse aviso.`
Name any uncommitted files; they stay in place because the checkout does not change.

A message the owner sent and nobody answered (the session guard starts this skill on top of
one) goes in verbatim, right under the title, as `## Mensagem pendente do dono`. Add what it
needs to make sense alone: the question it answers ("sim", "2"), the path of any attached file.
Do not answer it here: `/retomar` answers it first, in the clean context. The one exception is
an attachment with no path on disk: answer that before the clear.

Then tidy, by name fragment, never by number (local only, `$H` does not index the project folder):
- this session's `[auto]` snapshot: `"$H" done <first 8 chars of the session id>`;
- `latest.md` or an older handoff only when the new file covers the same task (read it first).

**Done when:** the file exists (re-read it once on the project mount), superseded entries are in
`done/`, and `"$H" list` shows the new file first (local only).

### Phase 3: Update (scripts/atualizar.py)
Skip in a project thread: plugins sync at the start of each new thread.
```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/atualizar.py"
```
Run it in the foreground (Bash `timeout: 600000`), never in the background: a background run ends
the turn before Phase 4, and the clear would kill it halfway. Updates every marketplace, each
enabled plugin in its own scope (skips `synced`), and `git pull --ff-only` on `~/.agents/skills`
only when it exists and is clean (never stash).
Runs after Phase 2 on purpose: a failed update never costs the handoff.
**Done when:** the script printed its `resumo:` line (exit 0 or 1), or the timeout cut it (report
it and go on to Phase 4 in the same turn).

### Phase 4: Clear this session and resume in it
**Desktop app**, in this order:
0. Nothing of value still running here: background commands, subagents and loops die with the
   clear. Wait for them or record them in the handoff.
1. From this session's own folder, run `"$H" virar <stem>`: it marks this session (only this
   one, once, 24h) to resume that handoff.
2. Print the Reconciliation block plus one line for the owner:
   `Vou limpar esta sessão agora. Quando ela ficar vazia, mande "oi" aqui: a mensagem religa a sessão e o handoff <stem> é retomado. Se nada começar, mande /retomar <stem>. Para voltar atrás: Undo clear.`
3. Call `mcp__ccd_session_mgmt__clear_session` with `session_id: "self"` as the LAST tool call
   and end the turn with one line: `Quando esvaziar, mande "oi".` Never say it resumes by itself.
   Keep the word neutral: "segue" or "ok" reads as the approval a handoff may be waiting for, and a
   bare wake-up word is never an approval. Invoking this skill is the owner's request for the
   clear: do not ask again.

The app opens the new process only when a message arrives after the clear; opening the session is
not enough. On its SessionStart, `handoff-resume.sh` reads the mark and sends `/retomar <stem>`
ahead of that message; without a mark it stays silent. The plugin and
`claude/settings.json` wire it. Keep the line in step 2 anyway: with the skills installed without
the hooks, the clear still works but the owner has to send `/retomar <stem>`. To wire it there,
add to `~/.claude/settings.json` (adjust the path if the skill lives elsewhere):
```json
{"hooks": {"SessionStart": [{"hooks": [{"type": "command", "command": "\"$HOME/.claude/skills/handoff/bin/handoffs\" hook --so-marca"}]}]}}
```

**CLI**, or `clear_session` missing, refused or denied: give two lines, `/clear` then
`/retomar <stem>`, and do not retry by another route. In the CLI, plugin updates need a restart
of `claude` instead of `/clear`.

**Project thread:** `message_coordinator` asking for a new thread whose first instruction is
`Invoque a skill retomar com o handoff <path> e siga.` plus the goal in two sentences. Attach
the owner's message that asked for this by id. Tell the owner the new thread is coming and stop
working here; resolve this thread only after the new one exists.

Still in this conversation when another message comes (the clear was refused or dropped): run
`"$H" virar --cancelar`, answer the pending message and the new one here, and take the pending
section out of the handoff. Queue the clear again only if the owner still wants it.

**Done when:** `clear_session` answered that the conversation will be cleared when the turn ends,
the two lines were printed, or the new thread is named.

## Reconciliation

```
VIRAR SESSAO: <project / task>
  Capture:     <memory paths | SKIPPED: reason>; push <sha | SKIPPED | BLOCKED: reason>
  Handoff:     <path>; archived <stems | none>
  Update:      <N plugins ok, M failed | skipped: project thread>
  Resume:      <this session, cleared at the end of this turn | CLI lines printed | new project thread>
  Open watch:  <owner gate, failed updates | (none)>
```

## Stop conditions

- Handoff not written: `BLOCKED: handoff`. Never clear without the file on disk and first in
  `"$H" list`.
- Memory neither written nor `SKIPPED`: halt before Phase 4.
- Any halt with a pending owner message: answer it here, in the same turn.
- `clear_session` or the coordinator refused: fall back to the CLI lines.

## Negative rules

- Do NOT archive another task's handoff, and never `handoffs done` by number.
- Do NOT tell the owner to type `/resume` in the app: it opens the session picker. `/retomar`.
- Do NOT open another session (`start_session`) for the resume unless the owner asks for one.
- Do NOT start the next task's work before the clear, and never `git stash`.
- Do NOT clear or archive any other session.
