# Upstream

Merged and rewritten from three skills, plus local additions. Not a vendored copy: edit freely.

| Source | Path | Commit | License | What came from it |
|---|---|---|---|---|
| https://github.com/dotnet/skills | plugins/dotnet-test/skills/test-anti-patterns | a273ceb | MIT (.NET Foundation and Contributors) | polyglot anti-pattern catalog, severity calibration, the "not a finding" list |
| https://github.com/levnikolaevich/claude-code-skills | plugins/quality-assurance-suite/skills/ln-55-test-suite-auditor (formerly ln-23) | 8098459 | MIT (Lev Nikolaevich) | evidence contract (PROVEN / NOT PROVEN), KEEP/REWRITE/DELETE/MERGE actions, PASS/CONCERNS/FAIL verdicts |
| https://github.com/gjalla/engineering | gjalla-test-audit | n/a | none declared | ideas only, rewritten: read the test next to the code, tautological mocks, tests that encode bugs, wave pruning, "delete before you write" |

Both MIT license texts are in `LICENSE` in this folder.

Local additions: every new test must fail once, mutation proof per stack, sampling for suites of 1,000+ tests, the CI guard with the `vacuo-ok` marker.
