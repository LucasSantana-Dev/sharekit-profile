# `claude/hooks/` (published hooks)

## What this profile ships

Install as a plugin (Claude Code 2.1.275 or later):

```text
/plugin marketplace add LucasSantana-Dev/sharekit-profile
/plugin install sharekit@sharekit-profile
```

The plugin wires the hooks below from `hooks.json`. `npx @lucassantana/sharekit install LucasSantana-Dev --include-hooks` wires the same set from `claude/settings.json`; use one route, not both. "On failure" says what happens when the hook crashes or times out.

| Event | Matcher | Script | On failure |
|---|---|---|---|
| SessionStart | startup\|clear\|compact | `adhd-session-start.sh` | allow |
| SessionStart | * | `handoff-resume.sh` | allow |
| UserPromptSubmit | * | `mode-reminder.sh` | allow |
| UserPromptSubmit | * | `session-length-guard.sh` | allow |
| PreToolUse | Read\|Grep\|Bash | `block-secret-reads.sh` | block |
| PreToolUse | Write\|Edit\|MultiEdit\|NotebookEdit | `protect-files.sh` | block |
| PreToolUse | Bash | `check-pr-automation-halt.sh` | block |
| PreToolUse | Bash | `check-stuck-loop.sh` | allow |
| PreToolUse | Bash | `check-idempotency.sh` | allow |
| PreToolUse | Write\|Edit\|NotebookEdit | `check-idempotency.sh` | allow |
| PreToolUse | Write\|Edit\|MultiEdit\|mcp__.*memory.* | `memory-scope-gate.sh` | block |
| PostCompact | * | `reinject-compact.sh` | allow |

Every other script in this folder ships unwired: it is called by a wired hook, by a skill, or is there for you to bind yourself. `scripts/check-marketplace.sh` fails CI if `settings.json` names a script that does not ship.

The rest of this file is the maintainer's live inventory (`~/.claude/hooks/`), which wires more hooks than the profile publishes. Scripts it names may not exist here.

## Maintainer live inventory (`~/.claude/hooks/`)

Last updated: 2026-10-02 (after Wave B lean-out: 23 bindings over 23 scripts, 38 scripts on disk)

## Source of truth

Hook bindings live in `~/.claude-env/settings/shared.json` (deep-merged with `settings/machines/<host>.json`, applied to `~/.claude/settings.json` by `~/.claude-env/bin/sync pull`). Editing `~/.claude/settings.json` directly works for the current session but can be overwritten on the next pull, so update `shared.json` as well.

To list what is really wired, read `~/.claude/settings.json`, not this file. Anything in `hooks/*.sh` that is not bound there is unwired.

## Wired hooks (live)

| Event | Matcher | Script | Purpose |
|---|---|---|---|
| PreToolUse | Bash | `bash-prefilter.sh` | Skip trivial commands, otherwise chain to `rtk-rewrite.sh` (rtk-owned, sha256-locked) |
| PreToolUse | Read, Bash | `block-secret-reads.sh` | Block secret-bearing reads and secret-shaped literals in commands |
| PreToolUse | Edit, Write, MultiEdit | `protect-files.sh` | Block edits to sensitive files |
| PreToolUse | Edit, Write, MultiEdit | `memory-write-guard.sh` | Secret redaction on the memory write path |
| PreToolUse | Bash, Write, Edit, NotebookEdit | `t2-gate-detect.sh` | Make the T2 autonomy gate observable (advisory context) |
| PreToolUse | Bash | `check-pr-automation-halt.sh` | Halt automation on PRs with comments or other authors |
| PreToolUse | Agent, Task | `check-analysis-agent-type.sh` | Analysis agents must use write-incapable types |
| PostToolUse | Write, Edit, MultiEdit | `skill-quality-gate.sh` | Skill quality gate on edits (calls `gate.sh`) |
| PostToolUse | * (async) | `tool-logger.sh` | Trajectory log, skill invocation log, rtk-miss log (one process) |
| SessionStart | startup, clear, compact | `adhd-session-start.sh` | Load the short form of the i-have-adhd rules (ADHD on by default) |
| UserPromptSubmit | * | `mode-reminder.sh` | Caveman, ponytail, agent-econ, ADHD anchor (ADR-0050) |
| UserPromptSubmit | * | `model-tier-router.sh` | Suggest a cheaper model for routine prompts |
| UserPromptSubmit | * | `session-length-guard.sh` | Never stops the prompt: past 200 calls since the last compaction, or idle past the cache TTL with 150k+ context, orders the model to run `/virar-sessao` first and answer the message after the clear; in cloud project threads orders a handoff to a new thread |
| UserPromptSubmit | * | `composite-router.sh` | Match prompts to composite skills |
| UserPromptSubmit | * | `team-mode-guard.sh` | Team mode and guest-repo detection |
| SessionStart | * | `harness-vitals.sh` | Surface silent harness failures, stale sqlrecall general index (`RAG_DB`, `RAG_HOME`, `~/.sqlrecall`, or legacy fallback), MEMORY.md over 180 lines, memory notes the last sync push left out of the mirror (ADR-0065), and skills catalog integrity (`check-catalog-integrity.sh`, incl. retired names; skipped until `~/.agents/skills` has skills#105) |
| SessionStart | * | `hook-selftest.sh` | Run the blocking hooks' regression suite |
| SessionStart | compact | `reinject-compact.sh` | Re-inject session facts, auto-handoff, precompact snapshot pointer and team-mode tag after a compact |
| PreCompact | * | `pre-compact-summary.sh`, `memory-extract.sh` | Handoff summary and memory snapshot before compaction |
| Stop | * | `knowledge-loop-nudge.sh` | Nudge `/knowledge-loop` at a considerable stopping point |
| SessionEnd | * | `session-cost-telemetry.sh`, `memory-extract.sh`, `tool-failures-flush.sh` | Cost telemetry, memory extractor (expensive sessions only), failure flush |
| SubagentStart, SubagentStop | * | `subagent-checkpoint.sh` | Per-subagent checkpoint record |

Also wired outside `hooks`: `statusline.sh` (statusLine). Memory sleep, roadmap aggregate and the rag report run from launchd, not hooks.

## Bash hook chain

```
Bash(<cmd>)
  └─► bash-prefilter.sh
       ├─ trivial cmd: exit 0
       └─ otherwise exec rtk-rewrite.sh (EC 0 allow rewritten, 1 passthrough, 2 deny, 3 rewrite+ask;
          EC 3 is silently dropped in bypassPermissions, see rtk-ai/rtk#1233)
After the call: tool-logger.sh logs outputs of 5KB or more that were not rtk-wrapped.
```

## Unwired but kept

Not bound in `settings.json`; each has a live caller or an open decision. Delete only after checking.

| Script | Why kept |
|---|---|
| `rtk-rewrite.sh` | Called by `bash-prefilter.sh`, `rtk-miss-detector.sh`, `harness-vitals.sh` |
| `gate.sh`, `history.sh` | Called by `skill-quality-gate.sh`, the scorecard and the roadmap-aggregate launchd job |
| `check-harness-drift.sh` | Used by the `sync-sharekit-profile` skill |
| `session-budget-guard.sh` | Unwired; calibrated by `scripts/session-budget-guard.calib.py` (its pair `rate-limit-watch.sh` is archived) |
| `skill-index.sh` | Referenced by `scripts/skill-prune.sh` |
| `grep-before-rag-nudge.sh` | Has 3 selftest checks; decide re-wire or drop with its tests |
| `auto-context-pack.sh` | Unwired; optional manual sqlrecall integration (below), legacy path retained; wiring decision remains with the owner |
| `complexity-classifier.sh` | Conflicting docs (a 2026-05-13 rescue decision, ``); owner decision pending |
| `eval-run.sh`, `eval-tasks.sh`, `eval-baseline.sh`, `check-idempotency.sh` | Eval cluster, possibly in use by another session |

Deleted in Wave B (recoverable from `~/.claude-env` git history): `tool-shortlist`, `cycle` and its callees (`deploy-watch`, `diagnose`, `distill`, `propose`, `memory-consolidate`, `dispatch`), `session-token-stop`, `message-counter`, `turn-counter`, `snapshot-compact`, `trajectory-log`, `skill-outcome-logger` and `rtk-miss-detector` (merged into tool-logger), `main-release-drift-nudge` and `memory-index-size-alert` (folded into harness-vitals), `sessionend-rag-sync`, `bash-repeat-cache`, `check-stuck-loop`, `compaction-guard`, `harness-drift-nudge`, `hotfix-followup-tracker`, `multiedit-nudge`, `post-compact-reset`, `rag-usage-tracker`, `release-branch-detector`, `repeat-read-guard`, `session-start-load`, and the inert `updatedToolOutput` hooks.

<a id="optional-sqlrecall-context-packs"></a>

### Optional LoreKite context packs

This profile leaves `auto-context-pack.sh` disabled. If you manually wire it to
`UserPromptSubmit`, set `SQLRECALL_PACK_PYTHON` to an interpreter with
[LoreKite](https://github.com/LucasSantana-Dev/lorekite) installed. The hook
accepts either `lorekite` or an existing `sqlrecall` installation. Use a separate
environment for each. Both packages and the older `shelfmark-rag` share
`pack.py`. If more than one is present, the hook logs `no-tool` and skips
context injection. Point it at a clean environment with a single supported
package. The hook never modifies your installation.

For a new environment, install the pinned LoreKite 1.2.0 source revision with
Git and Python 3.10+ (macOS or Linux). Use a regular
install so the distribution metadata lists `pack.py`, which the hook needs.
An editable checkout can omit that file from the metadata.

```bash
python3 -m venv "$HOME/.venvs/lorekite"
export SQLRECALL_PACK_PYTHON="$HOME/.venvs/lorekite/bin/python"
"$SQLRECALL_PACK_PYTHON" -m pip install "git+https://github.com/LucasSantana-Dev/lorekite.git@68ae4c78c058b9f4d7023c78d8526a8626c47f28"
"$HOME/.venvs/lorekite/bin/lorekite-build"
```

On first run, edit the generated `sources.yaml` under `RAG_HOME` (default
`~/.sqlrecall`) to select your sources, then rerun
`"$HOME/.venvs/lorekite/bin/lorekite-build"`. Launch Claude Code with
the same `RAG_HOME` and exported `SQLRECALL_PACK_PYTHON`. The latter must
be an absolute interpreter path (on Windows, e.g. `C:/path/to/venv/Scripts/python.exe`).
The hook runs the installed `pack.py` directly.

- Run only in a repository classified `verified:solo` by `repo-mode.sh --strict`.
  The event must supply a nonempty absolute cwd string pointing to an existing
  directory; there is no hook-process PWD fallback on the portable route. It
  requires a valid Git worktree, successful remote lookup and either a
  verified personal origin/history or an explicit untracked, non-symlinked local
  `solo` marker (`.agents/mode`). A local repository without remotes requires the
  marker. Cooperative overrides are still honored; Git errors, unknown posture,
  and older classifiers skip the portable pack. `RAG_HOME`/`RAG_DB` and client selection
  remain the installed package's responsibility; the hook runs from the event's project cwd.
- The portable route includes indexed context only (no `--diff` file-header
  fallback), keeping the 800-token budget, a literal 3500-byte output cap
  (including the final newline), timeout and `CLAUDE_AUTO_CONTEXT_PACK=off` switch. If the selected package is absent it
  logs a `no-tool` event rather than falling back to an unrelated index. If
  `SQLRECALL_PACK_PYTHON` is unset the prior `DEV_ROOT/rag-index` behavior remains.

## Conventions

- Start with `#!/usr/bin/env bash` and `set -euo pipefail` (or `set -uo pipefail` when the hook tolerates command failures).
- Stay bash 3.2 safe: no `declare -A` (the selftest gates this).
- Bind with `${CLAUDE_DIR}/hooks/<name>.sh` in `shared.json`; `apply_settings` expands the placeholder.
- Exit 0 unless the hook intends to block. PreToolUse: `0` allow, `2` block (stderr shown to the model), other non-zero is a non-blocking error.
- Read stdin for the tool payload (a JSON envelope).
- Hook edits take effect live in-session, no restart needed.

## Adding a hook

1. Create `hooks/<name>.sh` following the conventions.
2. Bind it in `settings/shared.json` under `hooks.<event>`.
3. Commit in `~/.claude-env`, then `~/.claude-env/bin/sync pull`.
4. Run `~/.claude/test/harness-selftest.sh` and trigger the event once.

## Known issues

- `apply_settings` deep-merge replaces rather than preserves: a hook only in local `settings.json` is wiped on the next pull. Fix it in `shared.json`.
- rtk integrity-checks `rtk-rewrite.sh` (`.rtk-hook.sha256`). Do not edit it; wrap behavior in `bash-prefilter.sh`.
