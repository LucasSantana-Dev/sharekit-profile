# Full Analysis Procedure

Internal steps for Full Analysis Mode. Run them in order; do not state them in the output.
The output is the one-line summary plus the JSON in `output-schema.md`.

## Step 1. Identify the input type

- **Planned workflow:** the user describes steps about to run.
- **Workflow script:** an inline script or a script path is provided. Read it.
- **Active session audit:** no plan given. Inspect the current tool-call pattern from context.

No clear structure (narrative only, no steps)? Stop and ask, per `rules.md` Escalations:
"How many independent tasks? What's the dependency graph?"

## Step 2. Map the dependency graph

- **Independent items** (parallel candidates): no dependency on each other's output.
- **Dependent items** (sequential): B uses A's output, so it must stay sequential.
- **Repeated lookups** (consolidate): the same file or query across several agents.
- Count the agents and note the model assigned to each.

When flagging parallelism waste, be explicit: "X and Y are independent but currently
sequential", not just "they could be parallel".

## Step 3. Check model tier fit

Compare each agent's task with `model-tiers.md`. Report mismatches only; correct tiers need
no mention. Typical waste: Opus on lookups, grep, formatting or read-only exploration.
Typical risk: a lighter tier on architecture, ADRs or 5+ step reasoning.

## Step 4. Check parallelism

- **Fan-out:** are independent items dispatched in one message (N agent calls), or one
  after another?
- **Pipeline:** is there a synchronization barrier that is not needed? Could stages overlap?
- **Estimate:** sequential N agents take about N times the slowest; parallel takes about the
  slowest single agent. Parallel raises total tokens (each agent pays its own context), so
  the tradeoff line is mandatory.

## Step 5. Check re-read waste

- Same file read by several agents: read once in the orchestrator, inject a summary.
- Same search or RAG query repeated per agent: run it once up front, inject the result.
- Large context re-injected per agent when only a slice is needed: pass the slice.
- Token delta: N agents x file_tokens vs 1 read + N x summary_tokens (see `rationale.md`).

## Step 6. Score and prioritize

- Rank findings by impact x ease. Label impact HIGH, MED or LOW.
- Give savings as numbers ("~75% tokens", "~3x faster"), marked as approximations, with
  the reasoning visible. Never invent precision.
- Include a concrete dispatch pattern for every parallelism or tier change (see `rules.md`).
- Cap inline findings at 3. Set `additional_findings_available: true` when more exist.
- Set `status`: OPTIMAL (no findings), FIXABLE (findings with a clear fix) or EXPENSIVE
  (structural waste that needs a redesign).
- `next_action` is one sentence: apply finding 1, or "no changes needed".

See `examples.md` for worked outputs.
