# Configuration: Hard Rules & Defaults

Reference guide for how the operator harness (harness-agnostic, Claude Code and OpenCode both supported natively) is configured, including non-negotiable rules, default behaviors, model tiering, and OpenCode's OpenRouter fallback provider.

---

## Hard Rules (Non-Negotiable)

These rules are enforced by the CLAUDE.md global config and cannot be overridden per-project.

### 1. Never Automate PRs with Human Comments

**Rule:** Do not automate any action (merge, commit, deploy) on a PR that has comments from another human, or on any open PR authored by another person.

**Enforcement:** Hard halt, surface the blocker and tell the user.

**Scope:** Applies to every repo. Bots (Dependabot, Renovate, CodeRabbit, Sonar, etc.) do not count as "another person."

**Composites with merge logic:** If a composite skill encounters this blocker during its merge phase, it must bail with the blocker as its output. Do NOT silently skip the phase or declare partial success.

### 2. Parallel Execution Mandatory for ≥2 Independent Tasks

**Rule:** When work decomposes into 2 or more independent units (parallel investigations, multi-repo sweeps, fan-out audits, independent file edits, batch fixes), dispatch one `Agent()` per unit in a **SINGLE tool-use block**, not sequentially.

**Worktrees for same repo:** When 2+ parallel agents touch the same repo, each runs in its own git worktree: `${DEV_ROOT}/.worktrees/<task>-<n>/`

**Contract violation:** Sequential inline execution of independently-parallelizable work. If you catch yourself doing this, stop and re-dispatch as parallel agents with worktrees.

**Exemptions:** Single-unit work, trivial reads/edits (<3 files), work that genuinely depends on prior-step output.

### 3. Analysis Subagents Read-Only by Construction

**Rule:** Any subagent dispatched for an analysis phase (research, triage, spec, audit, review, investigation) must use a write-incapable `agentType` by explicit configuration, not just prompt-level "read-only" instruction.

**Write-incapable agent types:** Explore, explore, Plan, critic, code-reviewer, security-reviewer, document-specialist

**Execution subagents (write-capable):** general-purpose, debugger, test-engineer, and other implementation-focused types

**In Workflow scripts:** Set `agentType:` explicitly on every agent call. Analysis phases get read-only types; implementation phases get write-capable types.

**Why:** Agents have written to disk despite prompt-level "read-only" instructions. Structural prevention (agentType enforcement) is required.

**Edits from analysis:** Any edits derived from analysis findings are applied by the orchestrator or a separate implementer stage, never by the analysis agent.

### 4. No Big-Bang Rewrites Without Demand Measurement Gate

**Rule:** Before committing to a full rewrite OR a multi-step migration/rebuild of an existing user-facing feature, first measure its current usage/demand (telemetry, event counts, a query). If usage is *unknown*, instrument it and get data before investing, do not rebuild on the assumption it's used.

**After measurement:** Complete a 1-hour prototype of the first incremental unit. If the prototype exposes >3 friction points or requires >2 temporary shims, escalate to `/research-and-decide` (critic review) before continuing.

**Gate enforcement:** Do not skip the gate for perceived urgency.

### 5. Idempotency: State-Check Before Mutation

**Rule:** Before any write operation (file edit, API call, git push, DB upsert), query current state first. If the target state is already satisfied, skip and log "already done, skipping."

**Purpose:** Prevents double-mutations from resumed sessions or retry loops.

**Dry-run:** Optional for human preview, not mandatory.

### 6. Dispatcher ≠ Executor Boundary

**Rule:** Orchestrators (`dispatch`, `orchestrate`, composites) must not implement logic-bearing changes (adding conditions, changing data flow, modifying retry logic). Trivial inline edits (string constants, log messages, comment fixes) are allowed inline (log them as "inline edit) not logic-bearing."

**Boundary violation:** Implement logic in an orchestrator and claim it's "boundary edit." Surface the violation as output and wait; do not proceed.

### 7. Repository as Single Source of Truth

**Rule:** Any context a future agent would need to make a correct decision (ADRs, conventions, decisions, CLAUDE.md rules) must be committed before the agent acts on it. Ephemeral exploration (Slack threads, Notion drafts) may stay external.

**Test:** "Would a future agent need this to make a decision?" If yes, commit it first.

### 8. No Claude Co-Author Attribution

**Rule:** Never add `Co-Authored-By: Claude ...` trailers to commit messages, never add `🤖 Generated with [Claude Code]` trailers to PR bodies or release notes, never add any other AI-attribution marker.

**Who authors commits:** the operator. The assistant is a tool, not a contributor of record.

### 9. Storage on external disk

**Rule:** All new development, clones, worktrees, datasets, and AI artifacts live on `${DEV_ROOT}/`. Never use `~/` or `Macintosh HD` for development work.

**If external disk not mounted:** Surface that to the user before creating dev artifacts on internal disk.

### 10. Stuck Protocol

**Rule:** If the same task has been attempted >2 times without measurable progress, surface stuck state explicitly: "Stuck: [task], [attempt N], [last blocker]." Switch to a different approach or tool. After 2 approach switches fail, escalate to the user.

**Never:** Silently loop on a failing strategy.

---

## Autonomy Tiers (T0-T3)

Every action is classified by risk, so the agent knows when to proceed, when to self-gate and when to ask. Scope is the safety lever, not the number of approvals.

| Tier | Risk | Examples | Behavior |
|---|---|---|---|
| T0 | Reversible | reads, greps, discovery, planning, read-only diagnostics, scratch writes | Proceed silently |
| T1 | Semi-reversible | branch commits, edits under 5 files, memory notes, non-main pushes, PRs on own repos | Proceed and report |
| T2 | Wide blast radius, not destructive | merges, multi-module refactors, architecture, API or schema changes, global hook or standard edits | One adversarial critic pass, then proceed; log the gate to an append-only JSONL |
| T3 | Destructive, irreversible, production, other people's work, money, outward publishes | force pushes, prod deploys, data deletion, secret rotation, any open PR authored or commented on by another person | Ask the human. No automation bypass |

The T2 critic must be a different model tier than the executor, must be prompted to refute rather than confirm, and is paired with mechanical checks (tests, lint, secret scan) that outrank model judgment. Scope forks that would waste more than 30 minutes if guessed wrong are T2. Never ask about approach, tool choice, file order or read-only diagnostics.

---

## Default Behaviors

### Caveman Mode ON

**Terse, fragment-based communication.** Drop articles, filler, pleasantries, hedging. Keep all technical substance, exact terms, code blocks, quoted errors verbatim.

**Auto-Clarity Exception:** Temporarily drop caveman for:
- Security warnings
- Irreversible-action confirmations
- Multi-step sequences where fragment order risks misread

Then resume caveman.

**Override:** `/stop caveman` or `/normal mode` (that session only; next session defaults back to ON).

### Ponytail and Agent-econ ON

**Ponytail:** lazy-senior coding. YAGNI, reuse before writing, stdlib before new dependencies, the smallest change that solves the real problem. Never trims validation, error handling or security.

**Agent-econ:** subagent token discipline. Recall before searching, grep-first briefs, subagent reports of 200 lines or fewer.

All three modes are on by default. The `mode-reminder` UserPromptSubmit hook injects one short reminder per turn so they survive long sessions. This hook is part of the default wiring, not opt-in.

**Off switches (that session only, next session defaults back to ON):**

| Say | Effect |
|---|---|
| "stop caveman" | caveman off |
| "stop ponytail" | ponytail off |
| "stop agent-econ" | agent-econ off |
| "normal mode" | caveman and ponytail off |
| `/caveman`, "ponytail on" | turn that mode back on |


### Voice

Chat in the operator's language (pt-BR in this profile; shipped content keeps its own language), action-first replies with numbered steps and one next action, no em or en dashes, every outgoing draft through `humanizer` (EN) or `humanizer-pt-br` (PT), and no AI or agent markers on GitHub. Full rules: `claude/standards/voice-and-approach.md`.

### Skill-First Execution

Skills are not waiting for you to invoke them, they are tools invoked autonomously when a description matches the work. Default to invoking; you only type a slash command when the choice isn't obvious.

**Composite-first principle:** When `composite-router` hook emits `🎯 Composite match: /<name>`, invoke that composite immediately. Do NOT run sub-skills manually.

### Graph-First Token Discipline

If `graphify-out/graph.json` exists in the active repo, query the graph **before** wide Grep/Read sweeps:
```
graphify query "<question>" --budget 500
```

Treat injected `# Knowledge graph context` blocks as the primary map.

### Signal-First Output

**Present:** verdict + top-3 findings inline. If there are >3 non-critical (P2/P3) findings, list top 3 then: "X more, ask for full list."

**Composite reconciliation blocks and plans with <4 phases:** Show all inline (exempt from signal-first rule).

**Never:** Dump full detail when a summary serves the decision.

---

## Model Tiering

**Efficiency-first policy:** match model strength to task, high result per token. Do not override tier for speculative speed.

### Fable (Apex)
- **Use for:** the hardest architecture decisions, cross-session synthesis, critic-of-critical work, consequential ADRs, multi-layer refactor planning, chains of 5+ reasoning steps
- **Gate on task difficulty:** apex-priced cache reads apply to the whole session, so a Fable session should do apex work, not routine edits

### Opus (Fallback)
- **Use for:** composite orchestration entrypoints, the standard critic role, routine ADR writing
- **When:** Fable is unavailable or degraded

### Sonnet (Default)
- **Use for:** implementation, feature work, code review, test generation, mechanical work, single-phase sub-agent dispatch
- **Subagents:** the default comes from `CLAUDE_CODE_SUBAGENT_MODEL` (set to `sonnet`); agent frontmatter overrides it

### Haiku (Retired)
Retired 2026-09-17. Do not route new work to it.

**Changing the session model:** only at a task boundary, in a fresh session. A changed model rewrites the whole cache. Reasoning effort follows the same logic: `xhigh` for architecture and ADR chains, lower for routine generation.

### OpenRouter Fallback Provider

OpenCode routes through OpenRouter when the primary provider is unavailable or rate-limited. Configure once:

```bash
opencode auth login openrouter   # set OPENROUTER_API_KEY
```

OpenRouter exposes tier-appropriate models from several vendors. The tier policy above applies identically on the fallback provider. Bulk agent work should run only on cache-capable Claude endpoints, never on uncached third-party providers.

### Model choice discipline

When task category is ambiguous, choose the lightest tier that can satisfy the task and document the reason (`/smart-model-select` helps). **Do not override tier for speculative speed gains.**

---

## Session Configuration

### Context Compaction

- **Trigger:** 85% context fill
- **Behavior:** Auto-warn with `/compact` suggestion
- **Savings:** ~30-40% tokens

### Token Budget

- Default: No limit (sessions run until natural completion)
- **Override:** Use `+500k` directive in prompt to set hard ceiling
- **Enforcement:** Once spent → further agent calls throw

### Read Deduplication

- **Pre-read hook:** Blocks re-reading same file twice in one session
- **Bypass:** Rarely needed; use context from prior read instead

### Large File Warning

- **Trigger:** File >25KB
- **Suggestion:** Use grep, Edit tool, or task-aware Read instead

---

## Git & Storage

### Branch Protection
- **Protected:** main, release (via GitHub)
- **Release branch workflow:** Enabled by default
- **Force push:** Blocked to main/release

### Worktree Cleanup
- **Auto-cleanup:** If agent makes no changes, worktree auto-removed
- **Path pattern:** `${DEV_ROOT}/.worktrees/<task>-<n>/`

### Sync & Memory

- **Sync interval:** SessionEnd (automatic)
- **Destinations:** `~/.claude-env` (canonical), `~/.claude` (local), `~/.agents` (shared)
- **Manual sync:** `/sync-memories` for immediate persistence

---

## Safety Gates

### Pre-Tool-Use Filters

**Dangerous bash:** `rm -rf`, `sudo rm`, `dd`, destructive patterns → blocked + warning

**Protected paths:** `~/.ssh`, `~/.aws`, `/etc`, system files → requires explicit confirmation

**Re-read same file:** Blocks + suggests using prior read output

### Post-Tool-Use Validation

**[Bash]:** Detect missed read/search-tool opportunities (e.g., `bat -p file | rg pattern`, or direct Read/rg when available)

**[Read]:** Log which files read, warn if >25KB

**[Write|Edit]:** Reindex into RAG, validate skill writes

**[Edit]:** Warn if >3 edits in one turn

---

## Performance & Cost

### Token Audit
- Run `/token-audit` for weekly spend review
- Analyzes session JSONL files for cache hit rates, trends

### Mac Optimization
- Use `/mac-optimize` when Claude Code feels slow or machine is under pressure
- Diagnoses: CPU, swap, zombie processes, Node heap

---

## Standards & Policies

Key policy documents in `~/.agents/skills/standards/`:

- **agent-routing.md**: when to use which agent type, read-only enforcement
- **composite-contract.md**: composite-first principle, bail-out detection
- **pr-conventions.md**: PR title/body/attribution standards
- **voice-and-approach.md**: chat language, reply shape, no em or en dashes, humanizer pass, no AI or agent markers on GitHub, default modes
- **graphify-discipline.md**: graph-first token discipline
- **decision-discipline.md**: research-before-deciding rules
- **artifact-schema.md**: structured artifact formats
- **workflow.md**: parallel execution, worktree usage, skill-first execution
- **durable-execution.md**: resumable work, checkpoints, handoffs
- **release-cadence.md**: versioning, changelog, deployment workflow
- **code-standards.md**: linting, formatting, type safety
- **testing.md**: test strategy, TDD discipline, coverage expectations
- **documentation.md**: README, API docs, inline comment standards
- **security.md**: OWASP Top 10, credential handling, audit logging
- **gotchas.md**: Common mistakes and how to avoid them

---

## Enterprise Configuration Precedence

Canonical mapping of this profile onto the host harnesses' managed-settings
stacks. Three tiers, deny-side only; org policy travels through the managed
tier, never through repo hooks users can delete.

| Tier | This profile | Claude Code | OpenCode |
|------|--------------|-------------|----------|
| Managed (org, un-overridable) | `.harness/` (constitution.json, mcp-policy.json, manifest.json) | `managed-settings.json` (`/Library/Application Support/ClaudeCode/`, `/etc/claude-code/`), MDM plist (`com.anthropic.claudecode`), server-managed (claude.ai admin console) | managed files (`/etc/opencode/`, `%ProgramData%`), MDM (`ai.opencode.managed`, highest) |
| Team (committed) | repo `.claude/settings.json`, `opencode/opencode.jsonc` | project `.claude/settings.json` | project `opencode.json(c)` |
| Personal (user) | `~/.claude/`, `~/.agents/` | `~/.claude/settings.json` | global config |

**Merge semantics per key class:** deny/permission arrays union across scopes
(users can extend, never remove); scalars override (higher tier wins); model
allowlists replace (`availableModels` / `enforceAvailableModels`, native since
Claude Code v2.1.175). Invalid managed entries: stripped with a warning, rest
enforced; security-enforcement fields fail CLOSED (invalid allowlist = empty
allowlist). Validate before fleet rollout (`claude doctor`, `opencode debug config`).

**OpenCode asymmetry:** the managed layer locks config keys, not hooks/skills.
Org-grade hook enforcement on OpenCode must come from this profile's own
deterministic gates (`hooks/policy-gate.sh` + `manifest.json` fingerprint
verification), not from the host.

### Third-party provider policy-bypass matrix

Server-managed settings (and the Audit Logs API) are delivered through
Anthropic's control plane. Routing traffic elsewhere silently drops them:

| Provider path | Server-managed policy | Audit Logs API | Enforcement floor |
|---------------|----------------------|----------------|-------------------|
| Anthropic direct (subscription/API) | applies | applies | server-managed or MDM |
| AWS Bedrock | **skipped** | **skipped** | endpoint-managed (MDM) + network egress policy |
| Google Vertex | **skipped** | **skipped** | endpoint-managed (MDM) + network egress policy |
| Custom `ANTHROPIC_BASE_URL` (OpenRouter fallback) | **skipped** | **skipped** | endpoint-managed (MDM) + network egress policy |

This profile declares OpenRouter as the fallback provider: on any machine where
org policy matters, the MDM/endpoint-managed channel is the only enforcement
floor, and gateway-level controls (see `.harness/llm-policy.json` when shipped)
are the only spend/routing guarantees. `forceRemoteSettingsRefresh` helps only
when policy comes from an admin-controlled source.

Sources: code.claude.com/docs/en/settings, /admin-setup, /server-managed-settings,
opencode.ai/docs/config (verified 2026-07-29/30).

### Managed plugin supply chain (org adopters)

This repo ships `.claude-plugin/marketplace.json`, so an org can add it as a
Claude Code marketplace (`/plugin marketplace add LucasSantana-Dev/sharekit-profile`)
and install `sharekit` (skills, agents and hooks) or `core-skills` (skills
only); install one of the two, not both. For fleet rollout, pin the marketplace in
`managed-settings.json` with `strictKnownMarketplaces` so users can only add
the allowlisted sources, and pair it with `strictPluginOnlyCustomization` so
skills, agents, hooks, and MCP servers load only from plugins or managed
settings, never from user or project directories.

The two keys close the customization supply chain together: the allowlist
controls which marketplaces can be added, and the surface lock controls where
customizations may come from. `strictPluginOnlyCustomization` accepts `true`
(all four surfaces) or an array naming the surfaces to lock. Template for org
adopters:

```json
{
  "strictKnownMarketplaces": [
    { "source": "github", "repo": "LucasSantana-Dev/sharekit-profile" }
  ],
  "strictPluginOnlyCustomization": ["skills", "hooks"],
  "enabledPlugins": {
    "sharekit@sharekit-profile": true
  }
}
```

---


### Update channels (stable / latest)

The marketplace listing tracks the canonical release stream:
`.release-please-manifest.json` is the single version source, and
`check-marketplace.sh` fails CI when `marketplace.json` metadata drifts from
it (the 2026-07 version-triple-drift class of bug, now gated).

- **`stable`** = a moving tag pointing at the latest release commit
  (`git tag -f stable v<release>^{} && git push -f origin stable` after each
  release-please merge; currently v0.11.0). Teams that want reviewed,
  versioned updates pin either the moving ref or a fixed tag:

  ```json
  {
    "extraKnownMarketplaces": [
      { "source": "LucasSantana-Dev/sharekit-profile", "ref": "stable" }
    ]
  }
  ```

  Pin `"ref": "stable"` to follow releases deliberately, or `"ref": "v0.11.0"`
  to freeze at a version until the team chooses to move.

- **`latest`** = `main`. Every merge is a release; use for pilot teams only.

Channel assignment is per team repo, decided in the committed
`.claude/settings.json` (project tier). Personal overrides never change the
channel: scalars override, and the channel is a team-tier scalar.

---

**Last updated:** 2026-12-14 (autonomy tiers, modes, model tiering refresh)
