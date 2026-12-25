---
name: review
description: Review changes since a fixed point (commit, branch, tag) on three axes, Standards, Spec and Behavior (runs old and new on the same inputs), in parallel. Use to review a branch, PR or WIP, "review since X", "did I break anything".
triggers:
  - review
  - code review
  - review changes
  - standards review
  - did I break anything
  - compare with the old version
---

Three-axis review of the diff between `HEAD` and a fixed point the user supplies:

- **Standards**, does the code conform to this repo's documented coding standards?
- **Spec**, does the code faithfully implement the originating issue / PRD / spec?
- **Behavior**, does the same input still give the same result, and do the guards still hold?

`review --behavior <fixed-point>` runs only the Behavior axis: it needs no spec, no issue tracker and no question.

The axes run as **parallel sub-agents** so they don't pollute each other's context, then this skill aggregates their findings.

The issue tracker should have been provided to you, if `docs/agents/issue-tracker.md` is missing, ask the user where issues live (run `/setup-matt-pocock-skills` if installed).

## Process

### 1. Pin the fixed point

Whatever the user said is the fixed point, a commit SHA, branch name, tag, `main`, `HEAD~5`, etc. If they didn't specify one, ask for it.

Capture the diff command once: `git diff <fixed-point>...HEAD` (three-dot, so the comparison is against the merge-base). Also note the list of commits via `git log <fixed-point>..HEAD --oneline`.

Before going further, confirm the fixed point resolves (`git rev-parse <fixed-point>`) and look at the diff and at `git status --short`. If only uncommitted changes exist, run Behavior alone and say that the other two axes had no commit to read. A bad ref, or no change at all, should fail here, not inside parallel sub-agents.

### 2. Identify the spec source

Look for the originating spec, in this order:

1. Issue references in the commit messages (`#123`, `Closes #45`, GitLab `!67`, etc.), fetch via the workflow in `docs/agents/issue-tracker.md`.
2. A path the user passed as an argument.
3. A PRD/spec file under `docs/`, `specs/`, or `.scratch/` matching the branch name or feature.
4. If nothing is found, ask the user where the spec is. If they say there isn't one, the **Spec** sub-agent will skip and report "no spec available".

### 3. Identify the standards sources

Anything in the repo that documents how code should be written, such as `CODING_STANDARDS.md` or `CONTRIBUTING.md`.

### 4. Spawn the sub-agents in parallel

Send a single message with three `Agent` tool calls. Use the `general-purpose` subagent for each.

**Standards sub-agent prompt**, include:

- The full diff command and commit list.
- The list of standards-source files you found in step 3.
- The brief: "Report, per file/hunk where relevant, every place the diff violates a documented standard. Cite the standard (file + the rule). Distinguish hard violations from judgement calls. Skip anything tooling enforces. Under 400 words."

**Spec sub-agent prompt**, include:

- The diff command and commit list.
- The path or fetched contents of the spec.
- The brief: "Report: (a) requirements the spec asked for that are missing or partial; (b) behaviour in the diff that wasn't asked for (scope creep); (c) requirements that look implemented but where the implementation looks wrong. Quote the spec line for each finding. Under 400 words."

**Behavior sub-agent prompt**, include:

- The merge base (`git merge-base <fixed-point> HEAD`), the diff command and commit list, and whether there are uncommitted changes: this axis runs the working tree, so it includes them.
- The absolute path of `references/behavior.md` and `scripts/compare.py` in this skill's folder.
- The brief: "Follow `references/behavior.md`. Do not edit the repo. Under 400 words."

If the spec is missing, skip the Spec sub-agent and note this in the final report. If the diff only touches prose, skip Behavior and say so. If the code comes from someone the user does not trust, tell the Behavior sub-agent to run nothing.

### 5. Aggregate

Present the reports under `## Standards`, `## Spec` and `## Behavior` headings, verbatim or lightly cleaned. Do **not** merge or rerank findings, the axes are deliberately separate (see _Why three axes_).

End with a one-line summary: total findings per axis, and the worst issue _within each axis_ (if any). Don't pick a single winner across axes, that's the reranking the separation exists to prevent.

## Why three axes

A change can pass one axis and fail the other:

- Code that follows every standard but implements the wrong thing → **Standards pass, Spec fail.**
- Code that does exactly what the issue asked but breaks the project's conventions → **Spec pass, Standards fail.**
- Code that does what was asked, in the house style, and silently drops an old case → **Standards and Spec pass, Behavior fail.**

Reporting them separately stops one axis from masking another.
