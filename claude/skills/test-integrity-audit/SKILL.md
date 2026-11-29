---
name: test-integrity-audit
description: "Audit and harden any test suite: find tests that cannot fail, tautological mocks, copied logic, flaky and skipped tests, prove it by mutation, and install a CI guard. Also the rule for writing any test. Use to review, write, prune or harden tests."
license: MIT
triggers:
  - audit tests
  - test audit
  - tests that cannot fail
  - vacuous assertion
  - tautological test
  - harden test suite
  - prune tests
  - mutation proof
  - fake coverage
  - is this test real
metadata:
  version: "1.0.0"
  sources: see UPSTREAM.md
---

# Test integrity audit

A green test that cannot turn red is worse than no test: it inflates confidence and protects nothing. This skill combines four things:

- the polyglot anti-pattern catalog from `dotnet/skills` test-anti-patterns (MIT);
- the hunt for tautological tests and the wave-based pruning idea from `gjalla/engineering` test-audit (no license declared, so the ideas are rewritten here, not copied);
- the evidence contract and portfolio actions from `levnikolaevich/claude-code-skills` test-suite-auditor (MIT);
- mutation proof and a CI guard, learned from a real incident where one file held 25 `ok(name, true)` calls and passed with the production code deleted.

It has two modes:

- **Rule mode:** applies every time you write or change a test, even outside an audit.
- **Audit mode:** when asked to review, audit, prune or harden a suite.

---

## Rule mode: every test you write or touch

1. **It has to fail once.** Break the code it guards: invert the condition, delete the line, swap the order, return empty. Watch the test go red, restore the code, and check with `git diff -- src` that nothing is left over. Say in the PR which mutation you made.
2. **Import production code.** A test that redefines the logic inside the test file passes with `src/` deleted. If importing the module has side effects (network, .env, a database opened on load), extract the pure part into its own module and test that.
3. **The expected value comes from outside the implementation.** It comes from the contract, the spec, or an independent calculation. Never run the function itself to produce the expected value, and never assert the value you told the mock to return.
4. **Literal assertions are banned.** Examples: `ok("x", true)`, `expect(true).toBe(true)`, `assert True`, `Assert.IsTrue(true)`, `assert!(true)`. The one exception is a branch that is only reached when the condition holds, with the opposite branch asserting false. It carries `// vacuo-ok: <reason>` on the same line.
5. **An exception is checked by type and message.** Use `pytest.raises(Type, match=...)`, `expect(fn).toThrow(/msg/)`, `assertThrows(Type.class)` or the equivalent, plus the exit code for a CLI. A `catch { threw = true }` accepts a syntax error or a missing module. `Assert.Fail` inside the `catch` passes when nothing throws.
6. **A limit needs data that reaches it.** "Respects the cap of 200" with 1 row passes with any cap. Insert cap+1 rows and assert the exact count. Test the floor too.
7. **A transformation gets an input that must change.** If the normalizer receives text that is already normalized, a no-op passes the test.
8. **Async is awaited.** `expect(p).resolves` without `await`/`return`, or a coroutine never awaited, passes silently.
9. **A skip is said out loud.** Use the framework's skip or print `SKIPPED: <reason>`. Never `if (!precondition) return`, a silent `continue`, or `exit 0`.
10. **A fixed list of files goes stale.** Discover files by glob, and fail if an expected one disappears.
11. **The name promises no more than the assertion covers.** "reset drops the session" has to use the old cookie and expect 401.
12. **Mock only at the boundary.** Mock external services (payments, third-party APIs, network). Do not mock your own database or ORM when SQLite, PGlite or a container is available. A chained mock of `db.select().from().where()` that ignores its arguments cannot catch a wrong table, wrong column or wrong WHERE.

---

## Audit mode

Track every checklist item below as **PENDING**, **PROVEN**, **CLEAN** or **NOT PROVEN**. Reading a file or delegating a step is not proof. The report goes out only when no item is PENDING.

### Phase 1: Map and baseline

1. Detect runners, frameworks, fixtures, snapshots and golden files, and check whether a coverage or mutation tool is already configured.
2. Count files by folder and by convention (`*.test.ts`, `*.integration.*`, `test_*.py`, `*_test.go`, `*Tests.cs`). Separate the layers: real database, mocked ORM, boundary mocks and E2E.
3. Read the CI config and see which suites are required. **A required suite that selects zero tests is a P0 finding.**
4. Run the suite and record duration, exit code, how many tests were discovered and how many ran, how many were skipped and how many were retried. Skipped and retried tests go into the inventory.
5. Map critical code: money, authentication and permissions, data integrity, destructive operations, confidentiality and migrations. That is where false confidence costs the most. If there is an incident or bug history, link each one to the test that should catch it.
6. Stay read-only until Phase 6.

### Phase 2: Mechanical sweep (whole suite, cheap)

Vacuous shapes are often split across several lines, so use multiline search (`rg -U`). Adapt the patterns to the stack.

```bash
# Literal / always-true assertion
rg -nU --pcre2 '\bok\(\s*("[^"]*"|`[^`]*`|\x27[^\x27]*\x27)\s*,\s*true\s*[,)]' tests   # custom JS/TS harness
rg -n 'expect\(\s*(true|false|\d+|"[^"]*")\s*\)\.(toBe|toEqual)\(' .                  # Jest/Vitest
rg -n '^\s*assert\s+True\b|assertTrue\(\s*True|assertEqual\(\s*(\w+)\s*,\s*\1\s*\)' .  # Python
rg -n 'Assert\.(IsTrue\(true|AreEqual\((\w+), \2\))' .                                 # .NET
rg -n 'assert!\(true\)|assert_eq!\((\w+), \1\)' .                                      # Rust
rg -n 'assertTrue\(\s*true\s*\)|assertEquals\((\w+), \1\)' .                           # Java/Kotlin
# Swallowed or generic exception
rg -n 'catch\s*(\([^)]*\))?\s*\{\s*(\}|\w+\s*=\s*true)' .
rg -n 'except(\s+Exception)?\s*:\s*(pass)?$|pytest\.raises\(Exception\)' .
rg -n 'toThrow\(\)|assertThrows\(Exception\.class|ThrowsException<Exception>|should_panic\]$|EXPECT_ANY_THROW' .
# Async without await
rg -n '^\s*expect\([^)]*\)\.(resolves|rejects)' .
# Skips and commented-out assertions
rg -n '(it|test|describe)\.(skip|todo)\(|\bx(it|describe)\(|@pytest\.mark\.skip\b|@Disabled|@Ignore|t\.Skip\(' .
rg -n '^\s*//\s*(expect|assert|Assert)\b|^\s*#\s*assert\b' .
# Reimplementation: test file with no import from source
rg -l --glob '*.{test,spec}.{ts,tsx,js}' . | while read -r f; do
  rg -q "from ['\"](\.\./)+(src|lib|app)/" "$f" || echo "no src import: $f"
done
# Flakiness
rg -n 'sleep\(|setTimeout\(|Thread\.Sleep|time\.Sleep|Date\.now\(\)|new Date\(\)|datetime\.now\(|Math\.random\(|random\.(random|randint)\(' tests
```

For each file, also look by reading, not just by grep, for:

- a test with no assertion at all;
- "coverage touching", a class that calls every public member and asserts nothing;
- `if (cond) { asserts }` with no `else` that reports the skip;
- `actual != old`, a weak oracle because it accepts any wrong new value;
- predictable output (JSON, CLI, HTML, text) checked only with `contains`.

### Phase 3: Cross-read against the code (where the risk is)

For each flagged or critical file, read **the test and the code it claims to test**. Ask the test one question: would a real bug here (wrong table, wrong column, inverted condition, wrong limit, renamed field) make this test fail?

Classes to find:

| Class | Signal | Severity |
|---|---|---|
| **Reimplementation** | zero imports from source, local `simulate*`/`handle*` functions mirroring `src` | Critical |
| **Tautological mock** | `mockReturnValue(X)` then `expect(result).toEqual(X)`; a mocked builder that ignores its arguments; a queue of mocked results | Critical |
| **Test that encodes a bug** | the fixture uses a field `src` never reads; the name says 403 and the assertion expects 404; inconsistent thresholds across services tested separately | Critical, fix the code **and** the test |
| **Empty, literal or missing assertion** | see Phase 2 | Critical |
| **Swallowed or generic exception, `Assert.Fail` in catch** | see Phase 2 | Critical |
| **Async without await** | see Phase 2 | Critical |
| **Limit without data / transformation fed already-transformed input** | the test would pass with a no-op or any cap | High |
| **Silent skip** | a guard that returns without notice; a fixed list with `continue` | High |
| **Flaky / order-dependent** | clock, random, sleep, mutable global state, setup that does not reset, a file shared between parallel processes | High (Critical if the order failure is demonstrated) |
| **Coupled to implementation** | reflection on private members, exact call counts on a collaborator instead of the result | High |
| **Redundant companion** | a mocked-DB test next to a real-DB test for the same class | Medium |
| **Duplicate** | 3 or more identical bodies changing one value. Distinct boundaries (zero, negative, null) are **not** duplicates | Medium |
| **Giant test, bad name, magic value, debug print, unreleased resource** | | Medium/Low |

**Not a finding** (do not inflate the list):

- table-driven tests with `t.Run` in Go/Rust;
- plain pytest `assert`;
- `if got != want { t.Errorf }` in Go;
- a round-trip with non-trivial input (valid metamorphic evidence, but ask for an independent representation when both sides could share the defect);
- a sleep in an integration test that measures its own timing;
- `ok(name, true)` marked `vacuo-ok` in a branch only reached when the condition holds;
- a slow test that alone protects a critical journey;
- a real dependency, which by itself is not a defect.

### Phase 4: Sampling (suites with 1,000+ tests)

Do not read everything in Phase 3. The order is:

1. every file flagged in Phase 2;
2. every test of critical code;
3. the oldest never-changed tests (`git log --diff-filter=A --format=%ad -- <file>`);
4. a random 5% sample of the rest.

Publish the vacuous rate in the sample, with the sample size. If the rate is above 10%, recommend a full sweep of that whole layer. Past 2,000 tests, sampling is mandatory, not optional.

### Phase 5: Mutation proof (the verdict)

A reading finding is a suspicion. The proof is to break the code and see whether the test notices:

| Stack | Tool |
|---|---|
| JS/TS | Stryker (`npx stryker run --mutate src/target.ts`) |
| Python | mutmut (`mutmut run --paths-to-mutate src/target.py`) or cosmic-ray |
| Java/Kotlin | PIT (`pitest-maven`/`gradle-pitest`) |
| .NET | Stryker.NET (`dotnet stryker -m target.cs`) |
| Go | gremlins or go-mutesting |
| Rust | cargo-mutants (`cargo mutants -f src/target.rs`) |
| no tool | manual mutation: `sed` on the target, run only that test, restore, check `git diff` |

Run mutation **only on suspect and critical modules**, never on the whole repo. A surviving mutant points at the weak assertion. Coverage finds candidates and proves nothing: a line "covered" by a mock that intercepted everything is not covered. For flaky tests, the proof is running the test alone, in the suite, shuffled, with a fixed seed and in parallel, and seeing which mode discriminates.

If the project has a `mutation-tester` agent, delegate this phase to it.

### Phase 6: Classify and fix (in waves, running the suite between each)

Every audited test gets one action: **KEEP**, **REWRITE**, **ADD**, **MERGE**, **DELETE** or **DEBT**.

| Wave | What | Action |
|---|---|---|
| 1 | tests that encode a bug | fix the code **and** the test; this comes first, because it hides a real production problem |
| 2 | a file that exercises no real code at all (pure reimplementation) | DELETE, or REWRITE if the behavior is critical |
| 3 | tautological sections inside useful files | DELETE the section, keep the rest |
| 4 | tautological tests with a real companion | DELETE the mocked version |
| 5 | tautological tests **without** a real companion | REWRITE against real code (test database, honest fake) and prove by mutation |
| 6 | rerun coverage | the drop is now the honest map of where protection is weak |
| 7 | critical gaps revealed | ADD |

Pruning rules:

- **Delete before you write.** Remove false confidence first, so the coverage report becomes an honest map.
- To delete, prove the test is obsolete or fully covered by another one. A regression guard for a known incident never goes on a heuristic.
- To merge, show the duplication, and keep the distinct scenarios and oracles.
- **Never turn a vacuous test into `skip` to "fix" it.** That only hides it again. A quarantine stays visible and has an owner.
- Use DEBT when the fix needs a human decision (for example, stamping the provenance of a golden file nobody checked). It goes into a named list inside the test itself, with a reason and a self-test that fails the list when it goes stale.
- Production code changes only go in when needed to make code testable (extracting the pure part) or to fix a bug you found. They keep the same behavior and come with a test.

### Phase 7: Permanent guard

1. **A CI test** sweeps the test folder with the Phase 2 literal-assertion patterns (multiline) and fails. It accepts only the `vacuo-ok:` marker with a reason of 10 or more characters. The guard has its own self-test:
   - known vacuous cases, including multiline ones, are caught;
   - real assertions are not caught;
   - a marker without a reason does not count.
2. **A section in the repo's CLAUDE.md/AGENTS.md** with the Rule mode above, so any session writing tests there follows it.
3. If the stack has a cheap mutation tool, an optional **incremental** mutation job (only the files in the diff) on PRs.

---

## Severity and verdict

- **P0 / Critical:** the test passes whether or not the code is right (false confidence), a critical behavior has no proof at all, or a required suite runs nothing.
- **P1 / High:** flaky, order-dependent, limit or transformation with a weak oracle, silent skip.
- **P2 / Medium:** real duplication, redundant companion, giant test.
- **P3 / Low:** naming, magic value, print, hygiene.

A systemic finding counts as **1 finding**, with the list of every affected test (e.g. "1 finding / 25 tests affected"). Severity describes the demonstrated failure mode. Do not inflate or downgrade to fill categories. **A clean suite is a valid result:** say so first, and say which suspicious constructs you ruled out and why.

The final verdict is one of:

- **PASS:** the required evidence is trustworthy and there is no critical gap.
- **CONCERNS:** only non-blocking risk.
- **FAIL:** a critical behavior has no proof, a required gate is failing, or there is false confidence on a critical surface.
- **BLOCKED:** a critical suite or oracle is unreachable and there is no alternative.

## Report

1. **Result:** the verdict and the count by severity (findings and affected tests).
2. **Scope and baseline:** tests discovered, run, skipped and retried; duration; how many were examined and how (sweep, reading, sample, mutation); the vacuous rate in the sample.
3. **Tests that encode a bug:** always first.
4. **Critical and High findings**, each with:
   - `file:line`;
   - the class;
   - the real defect that would pass today;
   - the mutation made and its result (survived or killed);
   - the concrete fix, with the **exact expected value** (never `// assert something here`);
   - the action.
5. **Medium and Low**, in a table.
6. **Adjacent gaps:** untested throw, null, limit or round-trip next to the findings. Kept separate from the anti-pattern count.
7. **What the tests do well.**
8. **Priority:** P0 now, P1 soon, the rest when the file is next touched.
9. **Completeness:** `Checklist: X/Y` and every NOT PROVEN item with its reason.

Before publishing, check:

- the summary counts match the listed findings;
- every test in scope is accounted for;
- no "wait, that is wrong" reasoning is left in the text.

## Pitfalls

| Pitfall | Fix |
|---|---|
| Calling a round-trip, clone or pass-through that *is* the contract tautological | Read the production code first. A missing invalid case is a gap, not a tautology |
| Rewriting the whole test when swapping the assertion was enough | Minimal diff |
| Running mutation on the whole repo | Only suspects and critical modules |
| Deleting a slow test that is the only one protecting a journey | Slow is not worthless |
| Confusing "coverage went up" with "protection went up" | Only mutation measures protection |
| Forgetting to restore code after a manual mutation | `git diff -- src` empty before committing |

## Related

- `test-driven-development`: writing the failing test first is the same rule applied before the code exists.
- `verify-before-done`: run it after the fixes land.
- `mutation-tester` agent: Phase 5 at scale.
