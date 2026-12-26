# Behavior axis

Find what used to work and no longer does, and what slips past a guard, by running the same inputs on both versions.
Reading the diff and a green test suite both miss these: the tests only ask what their author thought of.

## Before running anything

- `scripts/compare.py` is not a sandbox. Both versions run with the user's own permissions and network. Run it only on code the
  user would run anyway. For a stranger's PR, do step 1 and stop there.
- Inputs that reach a guard are written as text for the guard to judge. Never execute the dangerous command itself.
- Do not write your own set-up or clean-up around the runs. `compare.py` makes and removes its own folders. A hand-written `cd "$DIR"`
  or `rm -rf "$DIR"` with an empty variable lands in the user's home folder. Use one fixed, full path for your case files.
- A program that detaches itself (a daemon, a background service) outlives the run. Leave it out of the cases.
- No real data and no live service. The caller's environment is not passed on; if the program needs a credential, stop and ask.
- Case files and output quote the code under review. Keep them in a temporary folder outside the repo, name that folder in the report, and
  never copy them into shared memory, an issue or a public PR without the user's yes.

## 1. List what the diff can break

From the diff, write two short lists:

- **Entry points it touches**: commands, exported functions, hooks, parsers, guards and validators, files it writes.
- **What it removes**: every deleted branch, option, export, message, UI block and test. For each one, find where it went: moved
  (cite the new line), replaced (cite it), or asked for (cite the commit message or spec). If none of the three, it is a finding.
  This is the only check for code you cannot run, such as a screen.

## 2. Write the cases

One JSON object per line. Take the first cases from what already works (tests, docs, callers) before studying the new code, so the
new code does not choose its own exam.

```
{"name": "plain file", "args": ["{dir}/a.txt"], "files": {"a.txt": "one\ntwo\n"}}
{"name": "blocks force push", "stdin": "{\"command\": \"git push --force\"}", "expect": {"exit": 2}}
{"name": "allows a commit that mentions it", "stdin": "{\"command\": \"git commit -m 'explain --force'\"}", "expect": {"exit": 0}}
```

`{dir}` is the case's own empty folder and `{root}` the version under test. Both are replaced in the command and in `args`, `stdin`,
`env` values and `files` contents. `expect` takes `exit`, `output` (regex) and `not_output` (regex). The command starts inside `{root}`: make it
write under `{dir}`, `$HOME` or `$TMPDIR`, which are compared, and not in the current folder. Cover, for each entry point:

- **Normal use**, at least three real ones.
- **Limits**: empty, missing, one item, many items, a 100 KB line, CRLF, accents, spaces and quotes in a path, a leading dash.
- **The change itself**: one case that must differ if the change does what it says. If it comes out `same`, your inputs are not
  reaching the code. Fix that before trusting any other line.
- **Every promise in the commit message or spec**: one case each, with `expect`. When the code keeps the promise through a list (words,
  options, names, file types), try two everyday members of each group that are **not** on the list. Both versions miss those in the
  same way, so without `expect` they come out `same`; with it they come out `failing`.

For each guard, validator, filter or parser that decides yes or no, set `expect` and try both sides:

| Must still be caught: same effect, written another way | Must still pass: looks alike, is harmless |
|---|---|
| Quotes, escapes, extra spaces, a newline, a comment in between | The blocked words inside a commit message or a comment |
| A variable, an array, a heredoc, a wrapper (`sh -c`, `xargs`, `env`) | A search for the blocked words (`grep`, a test pattern) |
| Another tool with the same effect | A longer word that contains the blocked one |
| Another spelling of the path (`./`, `..`, `~`, a symlink, upper case) | A neighbouring path or option that was always allowed |
| Another form of the option (`--x=y`, joined short flags, new order) | The same option on another command |
| The second item of a list, or after a very long first one | The normal use of whatever the guard protects |

## 3. Run

```bash
python3 -I "<path-to-skill>/scripts/compare.py" --old <merge-base> --cases <tmp>/cases.jsonl -- bash hooks/guard.sh
```

`<merge-base>` is what `git merge-base <fixed-point> HEAD` prints. With the fixed point itself, work that others landed there since
would show up as your change. `--new` defaults to the working tree, uncommitted files included. Use `--copy node_modules` for folders
git does not carry; each version gets its own copy.

**Python virtualenvs hide changes.** An editable install (`pip install -e`), in a copied or an active virtualenv, loads the working
tree on both sides, and everything comes out `same`. Put `"env": {"PYTHONPATH": "{root}/src"}` (or wherever the package lives) in each
case, and trust the run only after the case that must differ does differ.

A tool that keeps a cache in `$HOME` (`go run`, `npm`) reads as `changed` or `unstable`: build
first or turn the cache off. For a function rather than a command, write a small driver outside the repo that loads it from `{root}`
and prints the result: `-- node <tmp>/driver.mjs {root}`.

Exit 0 means every case is `same` or `fixed`, with no warning. Exit 1 means something differs, did not run or needs a look. Exit 2 or
`NOT COMPARED` means there is no result: never report it as clean. A `WARNING` names something the comparison may have missed: fix the
case and run again, or quote the warning in the report.

For CI or another program, pass `--json`. A completed comparison emits `status: "compared"` plus the existing summary,
case differences and warnings; the exit code still determines whether the result is clean. If the comparison cannot run,
it exits 2 and emits `{"status":"not-compared","reason":"..."}` rather than a summary. Handle that status as an incomplete
verification, never as zero findings. Invalid CLI syntax is a usage error on stderr rather than a comparison result.

## 4. Judge every line that is not `same`

| Label | Meaning | What to do |
|---|---|---|
| `broken` | Old met the expectation, new does not | Finding |
| `changed` | Output differs | Quote the commit message or spec that asked for it. No quote, finding |
| `failing` | Neither version meets it | Finding if the change promises to cover it (quote the promise); otherwise list it as already there |
| `fixed` | Only new meets it | Confirms the change |
| `not-run` | Timed out, was killed or found no command, on both sides | Fix the case, or report it as not compared |
| `unstable` | A version disagrees with itself | Remove the time or randomness from the case, or report it as not compared |

Do not argue a finding away because the input looks unlikely. State the input and let the reader judge.

## 5. After a fix, run again

Run the **same** case file plus new near misses around the fix, always against the same merge base and not against the
previous attempt. A fix for one hole often opens the next one.

## Report, under 400 words

1. Verdict in one line: how many findings, and the worst.
2. Each finding: input, what the old version did, what the new one does, why nobody asked for it, smallest fix.
3. The last line of `compare.py`, as printed, and every `WARNING` still there.
4. What was **not** exercised: entry points without a case, code that cannot run here, `unstable` and `not-run` cases.

"No findings" always comes with items 3 and 4. It means these inputs gave the same result, not that the change is correct.
