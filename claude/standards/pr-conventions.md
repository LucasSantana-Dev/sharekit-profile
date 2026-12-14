# PR Conventions

Shared rules for any PR opened from this account, regardless of which composite
creates it (`/merge-confidently --open`, `/hotfix`, `/dep-sweep`,
`/repo-bootstrap`, `/pr-flow`).

## Branch naming

`<type>/<short-slug>` where `<type>` is one of:

- `feat/<slug>` — new functionality
- `fix/<slug>` — bug repair, no behavior change beyond the fix
- `chore/<slug>` — tooling, config, deps, non-user-visible
- `docs/<slug>` — docs-only
- `refactor/<slug>` — code reshape, no behavior change
- `hotfix/<slug>` — emergency, branched from main
- `chore/repo-bootstrap` — bootstrap PR (machine-generated)
- `deps/<batch-date>` — `/dep-sweep` batched bumps

Slugs are kebab-case, ≤40 chars. No issue numbers in the slug — they go in
the PR body. No dates in the slug except for `deps/<batch-date>`.

## Commit messages (conventional commits)

Squash-merged PRs use the PR title as the commit subject; non-squash merges
require every commit on the branch to follow conventional-commits format:

```
<type>(<scope>)?: <subject>

<body — what + why, not how>

<footer — Closes #, BREAKING CHANGE:, Co-Authored-By:>
```

Types: `feat`, `fix`, `chore`, `docs`, `refactor`, `perf`, `test`, `build`,
`ci`, `style`, `revert`.

Subject rules:
- ≤72 chars, imperative mood, no trailing period
- Don't repeat the type in the subject (`fix: fix the bug` is bad)
- Mention the user-visible effect, not the file changed

`BREAKING CHANGE:` footer triggers a major version bump in the next
release-please release. Use sparingly; prefer additive changes with deprecation
warnings.

## PR title

`<type>: <subject>` matching the squash commit.
No `[WIP]` prefixes — use Draft state instead.

## PR body (template)

Every composite-opened PR includes:

```
## What
<one or two paragraphs of user-visible effect>

## Why
<context, link to issue or incident>

## How
<implementation notes only if non-obvious; otherwise omit>

## Risk
<what could break, how it was mitigated; for /hotfix include blast radius>

## Tests
<what was added or why none was needed>

## Changelog
<exact line that will land in CHANGELOG.md [Unreleased] section>
```

The `Changelog` field is the source of truth for what `/merge-confidently --open`
appends. Omitting it triggers a refusal from `/merge-confidently --open`
Phase 0 — no silent CHANGELOG entries.

## Required checks (gating merge)

Every PR must pass before merge:

1. CI green (all required workflows defined in `.github/workflows/`)
2. At least one approving review OR repo's branch protection minimum
3. No unresolved threads from CodeRabbit / Greptile / Sonar / human reviewers
4. No merge conflicts with base
5. Branch is up-to-date with base (or rebase-on-merge is configured)
6. Base is `main` (trunk-based default for all repos under this account) —
   or the configured `release_branch` for a repo that's explicitly opted
   into the release-train exception, see `standards/release-cadence.md
   #Exception`
7. For `/hotfix`: severity gate documented in PR body, regression test present

`/pr-merge-readiness` aggregates all of these into a single MERGE / WAIT / FIX
verdict. Use it before clicking merge.

## Merge method

- Default: squash (one PR = one commit on the integration branch)
- Exception: PRs explicitly opened with merge-commit intent (rare; document
  in PR body why)
- Never rebase-merge unless the repo's `branch protection` requires it

`gh pr merge --admin` is forbidden. The `gh api ... rulesets` mutation is
forbidden. Both are blocked at the `PreToolUse` hook layer.

## Exempt repos (direct push to main allowed)

Default for every repo under this account is PR-required: a direct push to
`main`/`release/*` is blocked by `hooks/check-pr-automation-halt.sh`. The list
below is the complete set of exceptions. Keep it tiny — each entry is a gate
that stops existing, so it needs a reason here, not just an entry in the hook.

| Repo | Why exempt | Server-side protection |
|---|---|---|
| `<github-user>/knowledge-brain` | Private, single-author memory vault. `skills/knowledge-loop/references/push-protocol.sh` pushes it from the session Stop hook every session; routing memory sync through a PR per session is friction with no reviewer on the other side. | **None** (`protected: false`, verified 2026-08-20) |

| `<github-user>/claude-env` | Private, single-author config mirror for `~/.claude`. 125 commits in 30 days, so a PR per config edit is ceremony. Requiring it bought nothing measurable: `harness-ci.yml` runs `on: push: [main]` as well as `on: pull_request`, so the structural gate, gitleaks, Socket and GitGuardian all run on a direct push too. Revisit if a second author joins, or if any required check becomes `pull_request`-only. | **None** (`protected: false`, verified 2026-08-21) |
| `<github-user>/<project-a>` | Private, single-author notes vault. Exempted by the owner on 2026-12-02. The only workflow is `automerge.yml` (on `pull_request`), so a direct push skips no check; it just does not go through automerge. Revisit if a second author joins or a check is added. | **None** (`protected: false`, verified 2026-12-02; private repo on the free plan, no branch protection or rulesets) |

Two things that make this honest rather than a loophole:

- **Matched on `owner/name`, from the git remote.** Not on the directory name,
  so a fork or a lookalike (`evil-knowledge-brain`, or someone else's repo of
  the same name) does not inherit the exemption. Both cases are covered by the
  hook's tests.
- **Only the PR-required rule yields.** Force-push stays blocked on exempt
  repos too, as does the AI-attribution check and the halt on another person's
  PR. An exemption is narrow or it is not an exemption.

**Where the list lives.** `PUSH_EXEMPTIONS_FILE` if set, else
`$CLAUDE_CONFIG_DIR/push-exemptions.txt`, else `~/.claude/push-exemptions.txt`.
Resolved this way so the mechanism works under OpenCode and other
Claude-compatible CLIs rather than assuming one harness layout.

**What the check actually resolves.** The remote named in the command, not
`origin`. An earlier version always read `origin`, so in a repo whose origin was
exempt, `git push upstream main` inherited the exemption and reached a different
repository. Commands with no refspec (`git push`, `git push origin`) resolve the
checked-out branch, so a bare push to a protected branch is gated like an
explicit one.

**Before trusting any repo's "second layer", verify it exists:**

```bash
gh api repos/<owner>/<repo>/branches/main --jq .protected
```

This list was created because knowledge-brain was already exempt in practice —
a bare `git push` (no refspec) was never caught by the hook, and the server had
no protection either. It was exempt by accident of command shape. Naming it
here makes the exemption reviewable. Related memory note (gotcha_brain_push_lacuna_sem_guarda_2026-08-20) is dated
advice: verify against the hook and server before acting on it.

## Reviewer behavior

When reviewing your own composite-opened PR:
- Read the diff, not just the description — composites can drift from intent
- Verify CHANGELOG line matches the actual change
- For `/dep-sweep`: spot-check at least one auto-merged PR before approving
- For `/hotfix`: confirm severity gate text in PR body matches reality
- For release-please PRs: confirm the proposed version against the conventional commits on `main`

## Stale PR policy

PRs sit at most 14 days open before `/branch-hygiene` flags them. The
remediation depends on state:

- Approved + green CI + no conflicts → composite re-prompts to merge
- Conflicts → composite re-prompts to rebase or close
- Red CI → composite re-prompts to fix or close
- No activity from author/reviewer → composite leaves a comment + flags
  for the next session

`/branch-hygiene` deletes the remote branch only after the PR is merged or
closed, never while it's open.

## Trunk-based default (no `release` branch)

All repos under this account are trunk-based as of 2026-07-23 — the long-lived
`release`-branch train is retired (release-cut is archived in `~/.agents/skills-archive/`).
`/merge-confidently` (`--open` to create the PR first) lands work on `main`;
release-please owns versioning in release-please repos (`/ship-it` in the
rest). Everything else in this standard still applies.

**Opt-in exception:** a repo may explicitly opt back into the retired
release-train per `standards/release-cadence.md#Exception`
(`.claude/release-cadence-config.json` with `model: "release-train"`). No
repo currently opts in. Where this standard says `main`, that repo instead
uses its configured `release_branch` — `/dep-sweep`'s base-branch resolution
and Required check 6 both already account for this.
