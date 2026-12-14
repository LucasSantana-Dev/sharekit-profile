---
name: uncomment
description: "Strip comments from source code with uncomment (github.com/Goldziher/uncomment), a tree-sitter CLI that removes only real comment nodes across 300+ languages, never text inside strings, and keeps TODO/FIXME, doc comments and lint directives by default. Use for 'remove the comments', 'this file is drowning in AI comments', 'strip the narration', cleaning generated code before review. Always dry-run first; it deletes WHY-comments too, so it is a scoped tool, not a repo-wide pass."
---

# uncomment

Wraps [uncomment](https://github.com/Goldziher/uncomment) (Rust, MIT, `uncomment-cli` on npm,
`uncomment` on PyPI/crates/Homebrew). Added 2026-09-20 at the operator's request. It is the
mechanical half of the harness's `commenting-policy` standard: the standard says which comments
to write, this tool deletes the ones that were not worth writing.

## Use when

- A file or directory came out of a generator (this agent included) narrating every line:
  `// increment the counter`, `# call the API`, `/* loop over items */`.
- The operator asks to remove comments, "clean this up", "strip the noise" on a **named scope**.
- Before a review or PR, to make the diff show code instead of prose.

## Do not use when

- The repo writes deliberate WHY-comments (systemins does, everywhere: rationale, sources,
  `corpus/**` citations, WCAG measurements). uncomment cannot tell a WHY from a WHAT; it removes
  every non-preserved comment node. Never run it repo-wide there; run it on the generated file
  only, then read the diff.
- The comment carries a directive the toolchain reads and the language is not one of the 50
  built-ins with default `preserve_patterns` (check `--dry-run --diff` output for `eslint-`,
  `noqa`, `pragma`, `type:`, `@ts-`, `biome-ignore`).
- Docstrings are the API docs (Python, Rust `///`): keep the default (`remove_docs = false`).

## Run without installing

`uv` and `npx` are both on this machine; no install needed:

```bash
uvx uncomment <path> --dry-run --diff      # preview, writes nothing
npx -y uncomment-cli@latest <path> --dry-run --diff
```

Installing is optional (`brew tap goldziher/tap && brew install uncomment`, or
`cargo install uncomment`); ask before adding it to the machine.

## Workflow

1. **Scope.** Name the files. Default is the files the current task generated or touched,
   never `.`.
2. **Preview.** `uvx uncomment <files> --dry-run --diff`. Read every removed line. Anything that
   answers "why" (a constraint, a source, an issue number, a measurement) stays: add it back
   with `--ignore "<token>"` or leave that file out.
3. **Apply.** Same command without `--dry-run`. Options that matter: `--remove-doc` (also
   docstrings; rarely wanted), `--remove-todo --remove-fixme` (kept by default), `--ignore
   "HACK"` (extra preserve pattern), `-j 0` (all cores; only for big trees).
4. **Re-verify.** Build/tests/lint of the project, then `git diff --stat`. If the diff is
   larger than the scope you named, something outside it was hit: revert and redo step 1.
5. **Persist only if the repo wants it.** `uncomment init` writes `.uncommentrc.toml` (detects
   languages; `--comprehensive` for all 50 built-ins). Adding it to a repo is a config change
   the owner signs off on; in team-mode repos it is T3. Config precedence: flags >
   local `.uncommentrc.toml` > `~/.config/uncomment/config.toml` > defaults. Per-path rules
   (`[patterns."tests/**/*.py"]`) exist for "keep everything in tests".

**Done when:** the named scope has no narration comments left, every preserved directive and
WHY-comment survived the diff review, and the project's build/tests/lint are green after the write.

## Outputs / evidence

- The `--dry-run --diff` output (or its line count) and the post-write `git diff --stat`, quoted
  in the task report. No `.uncommentrc.toml` unless asked.

## Failure / stop conditions

- Diff touches files outside the named scope: revert, narrow, rerun.
- A removed comment cited a source, issue, ADR or measurement: restore it; that file is not
  a candidate.
- Grammar download fails offline (306 languages are fetched on demand): note it, do not
  fall back to regex tools.

## Related

- `commenting-policy` standard (what to keep), `repaint` Phase 4 and review mode (UI slop),
  `pr-review-toolkit:comment-analyzer` (judges comment accuracy; use it to decide what to keep,
  this skill to delete the rest), `code-simplifier`.
