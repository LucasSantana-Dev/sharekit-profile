---
name: virar-sessao
description: "Turn the page on a session: save memory (knowledge-loop), write ONE named handoff, update plugins, then continue in a fresh session or thread that resumes the handoff by itself. Triggers: /virar-sessao, virar sessão, limpar a sessão e retomar, clear and resume. Not for a save that keeps working here (knowledge-loop)."
user-invocable: true
---

# virar-sessao

Close this session's chapter cleanly and continue in a clean one. The value is the order
and the tidy handoff list: a session left with an `[auto]` compaction snapshot plus a stale
`latest.md` makes the next session guess. This composite leaves exactly one obvious handoff,
loads updated plugins (an update only applies in a new session), and starts the resume
without the owner retyping anything. Reply in the owner's language.

`H` below is the handoff index script shipped with the `handoff` skill:
```bash
H="${CLAUDE_SKILL_DIR}/../handoff/bin/handoffs"   # sibling skill, same plugin or ~/.claude/skills
```

## When this fires

- `/virar-sessao`, "virar sessão", "trocar de sessão", "limpar a sessão e retomar".
- Context is heavy (>70%), the session guard blocked a long session, or the session is past
  the 1h cache TTL and the next step is new work.
- Not for a plain save with work continuing here: that is `knowledge-loop` checkpoint.
- Not for picking a handoff in an already fresh session: that is `/retomar`.

## Where am I

Pick the surface once, it decides Phases 2 to 4:
- **Project thread** (claude.ai project; `mcp__hearthbot__message_coordinator` exists):
  handoffs go to `/mnt/project-files/handoffs/`, the container is thrown away.
- **Desktop app** (`mcp__ccd_session__start_session` exists, load it with ToolSearch if deferred).
- **CLI** (neither): the owner types two lines at the end.

## Workflow

### Phase 1: Capture (knowledge-loop, checkpoint)
Run `knowledge-loop` checkpoint (Phases 1 to 3 and its push). An unavailable brain clone means
memory goes to the session's memory tools, push is `BLOCKED`, the chain continues. Do not ship
project code unless the owner asked; report a dirty or unpushed tree.
**Done when:** memory written or `SKIPPED: no memory changes`, and push DONE/SKIPPED/BLOCKED.

### Phase 2: Hand off (handoff, one named file)
Write the handoff yourself to a named file, never `latest.md`:
```bash
D="$("$H" dir)"                                   # project thread: D=/mnt/project-files/handoffs
mkdir -p "$D"; F="$D/$(date +%Y-%m-%d)-<task-slug>.md"; test -e "$F" && echo "EXISTS: pick another slug"
```
Structure from `handoff/references/template.md`: state, the exact next action as a
copy-paste command, gotchas, active owner rules, and any owner gate quoted with its date.
At most ~2000 words; reference PRs, ADRs and memory by path. Then tidy, by name fragment,
never by number (local only, `$H` does not index the project folder):
- this session's `[auto]` snapshot: `"$H" done <first 8 chars of the session id>`;
- `latest.md` or an older handoff only when the new file covers the same task (read it first).

**Done when:** the file exists (re-read it once on the project mount) and superseded entries
are in `done/`.

### Phase 3: Update (scripts/atualizar.py)
Skip in a project thread: plugins sync at the start of each new thread.
```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/atualizar.py"
```
Updates every marketplace, each enabled plugin in its own scope (skips `synced`), and
`git pull --ff-only` on `~/.agents/skills` only when it exists and is clean (never stash).
Runs after Phase 2 on purpose: a failed update never costs the handoff.
**Done when:** the script printed its `resumo:` line (exit 0 or 1).

### Phase 4: Resume clean
- **Project thread:** `message_coordinator` asking for a new thread whose first instruction is
  `Invoque a skill retomar com o handoff <path> e siga.` plus the goal in two sentences. Attach
  the owner's message that asked for this by id. Tell the owner the new thread is coming and
  stop working here; resolve this thread only after the new one exists.
- **Desktop app:** `start_session` with `initiation: "user_asked"`, `context: "fresh"`, model
  and effort inherited, prompt `Invoque a skill retomar com o argumento <stem> e siga o handoff.`
  When the next action waits on the owner, append the concrete check:
  `Antes de qualquer mudança, confira <check>; se o aviso do dono (<date>) não veio, reporte em 3 linhas e pare.`
  Next action continues this checkout: `use_worktree: false`, and this session must not be
  archived while the new one works. New branch from base: `use_worktree: true`,
  `source_branch: <base>`, only after this tree is committed and pushed.
- **CLI:** give two lines, `/clear` then `/retomar <stem>`; plugin updates need a restart of
  `claude` instead of `/clear`.

**Done when:** the new thread or session is named, or the two lines were printed.

## Reconciliation

```
VIRAR SESSAO: <project / task>
  Capture:     <memory paths | SKIPPED: reason>; push <sha | SKIPPED | BLOCKED: reason>
  Handoff:     <path>; archived <stems | none>
  Update:      <N plugins ok, M failed | skipped: project thread>
  Resume:      <new thread/session | CLI lines printed>
  Open watch:  <owner gate, failed updates, shared checkout | (none)>
```

## Stop conditions

- Handoff not written: `BLOCKED: handoff`. Never open a new session without one.
- Uncommitted work and the next action needs a new branch: halt before Phase 4 and ask to
  commit. Never `git stash`.
- `start_session` or the coordinator refused: fall back to the CLI lines.

## Negative rules

- Do NOT archive another task's handoff, and never `handoffs done` by number.
- Do NOT tell the owner to type `/resume` in the app: it opens the session picker. `/retomar`.
- Do NOT start the next task's work here after Phase 4; the new session does it.
- Do NOT archive or clear this session without the owner's yes.
