#!/usr/bin/env bash
# UserPromptSubmit hook: pattern-match user prompt against composite skill triggers
# and inject a one-line "consider this composite" hint when a strong match is found.
#
# Cheap (<50ms): pure bash regex against keyword sets. Never blocks. Outputs JSON
# additionalContext (seen by the model; systemMessage is UI-only) that biases Claude toward invoking the composite.
#
# Composites take precedence over individual skills (composite-first principle in
# ~/.claude/standards/skill-authoring.md (Trigger map)).
#
# PRUNED 2026-07-09 (21d usage audit + T2 critic gate): removed 17 zero-use match
# branches (dep-sweep, repo-bootstrap, feature-from-zero, fix-the-suite, security-sweep,
# mcp-care, onboard-new-repo, refactor-pipeline, session-bootstrap, sentry, sonar-check,
# orphan-hunt, generate-tests, changelog-update, prisma-migrate, naming-consistency,
# coupling-map, scope-and-execute). Skills stay invocable via explicit /name — only the
# auto-hint is gone. DELIBERATELY KEPT despite zero use: incident-response + debug-deep
# (emergency paths — asymmetric cost of a missed prod-incident route vs 2 branches of
# token noise). 14-day false-negative watch; restore any branch from git if misses show.
set -uo pipefail

# `timeout` is absent on stock macOS: use gtimeout, else a python3 stdlib shim, else no limit.
if ! command -v timeout >/dev/null 2>&1; then
  if command -v gtimeout >/dev/null 2>&1; then
    timeout() { gtimeout "$@"; }
  elif command -v python3 >/dev/null 2>&1; then
    timeout() {
      python3 -I -c 'import subprocess, sys
try:
    sys.exit(subprocess.run(sys.argv[2:], timeout=float(sys.argv[1])).returncode)
except subprocess.TimeoutExpired:
    sys.exit(124)
except OSError:
    sys.exit(127)' "$@"
    }
  else
    timeout() { shift; "$@"; }
  fi
fi
command -v jq &>/dev/null || exit 0

INPUT=$(cat 2>/dev/null || true)
PROMPT=$(printf '%s' "$INPUT" | python3 -I -X utf8 -c '
import json, sys
try:
  d = json.loads(sys.stdin.read() or "{}")
  print(d.get("prompt") or d.get("user_prompt") or "")
except Exception:
  print("")
' 2>/dev/null)

# Skip very short or very long prompts (signal too noisy)
LEN=${#PROMPT}
[ "$LEN" -lt 7 ] && exit 0  # was 12; "ship it" (7 chars) is a real routable prompt (E5 data)
[ "$LEN" -gt 4000 ] && exit 0

# Lowercase for matching
P=$(printf '%s' "$PROMPT" | tr '[:upper:]' '[:lower:]')

# A prompt that starts with /name is a slash command the user already invoked.
# Since Claude Code 2.1.299 this hook runs before that command expands, so
# matching it here would ask for the same skill a second time.
case "$P" in /[a-z]*) exit 0 ;; esac

# Match a composite. Order matters: more specific matches first.
# Each line: regex pattern → composite name → why
match_composite() {
  # PRODUCTION-IMPACTING (must come before debug-deep)
  if echo "$P" | grep -qE '\bprod\b.{0,15}\bdown\b|production.{0,15}(down|broken)|users.{0,15}(are )?reporting|sentry.{0,15}firing|prod incident|outage|hotfix.{0,20}prod|503|504|5[0-9][0-9] error'; then
    echo "incident-response|prod-impacting language detected"
    return 0
  fi

  # SHIP-TO-PRODUCTION (post-merge)
  if echo "$P" | grep -qE 'deploy (to )?prod|ship to prod|cut a release|release this|push to production|go live'; then
    echo "ship-it|deploy-to-prod intent"
    return 0
  fi

  # HOTFIX (must come before generic merge / incident-response already returned above)
  if echo "$P" | grep -qE '\bhotfix\b|emergency (fix|patch)|\bp0\b|\bsev-?[12]\b|cant wait for release|cannot wait for release|users cant .{0,20}right now'; then
    echo "hotfix|hotfix-bypass intent"
    return 0
  fi

  # TAG A VERSION (ship-it --from tag; release-cut folded)
  if echo "$P" | grep -qE 'tag a version'; then
    echo "ship-it|release intent (tag a version: use ship-it --from tag only if the version is already bumped; otherwise changelog-update --bump first)"
    return 0
  fi

  # TRAIN-ONLY PHRASES (release train retired; trunk release via ship-it)
  if echo "$P" | grep -qE 'cut (the |a )?release|promote release|release-train|ship the batch|release branch .{0,15}(to|into) main'; then
    echo "ship-it|release intent (release train retired; trunk release)"
    return 0
  fi

  # INCIDENT POST-MORTEM (Phase 3 of incident-response)
  if echo "$P" | grep -qE 'postmortem|post-mortem|incident review|what did we learn|incident write-?up|write up (the )?incident'; then
    echo "incident-response|postmortem intent (Phase 3)"
    return 0
  fi

  # BRANCH HYGIENE (stale branches + worktrees)
  if echo "$P" | grep -qE 'branch hygiene|clean up .{0,15}branches|prune .{0,15}branches|stale (branches|worktrees)|dead worktrees|git is a mess|too many branches|delete merged branches'; then
    echo "branch-hygiene|branch-cleanup intent"
    return 0
  fi

  # VERIFY-BEFORE-DONE (must come before merge/ship intents — "is this ready to merge" is a readiness CHECK, not a merge action)
  if echo "$P" | grep -qE 'is this ready (to|for) (ship|merge|release)|can i (ship|merge|release) (this|now|it|yet)|verify (everything |all gates )?before (ship|merge|done|release)|double[- ]check before (ship|merge|release)|pre-?ship check|pre-?merge check'; then
    echo "verify-before-done|pre-ship-verification intent"
    return 0
  fi

  # OPEN PR only (pr-flow opens; the merge composites below do not open PRs).
  # "open a pr and merge" still falls through to the merge branch.
  if echo "$P" | grep -qE 'open (a |the )?(pr|pull request)\b' && ! echo "$P" | grep -qE 'merge|land|ship'; then
    echo "pr-flow|open-pr intent"
    return 0
  fi

  # MERGE PR (merge-confidently; pr-to-release folded into --open)
  if echo "$P" | grep -qE 'merge this|merge the pr\b|ship this pr\b|ready to merge|can i merge|open (a )?pr and merge|land this'; then
    if echo "$P" | grep -qE 'open (a |the )?(pr|pull request)\b'; then
      echo "merge-confidently|merge intent (use --open if no PR exists)"
    else
      echo "merge-confidently|merge intent"
    fi
    return 0
  fi

  # WHOLE-PROJECT HEALTH
  if echo "$P" | grep -qE '(audit|health check) (this |the |my )?(repo|project|codebase)|is (this |the )?(repo|project) healthy|tech debt review'; then
    echo "audit-deep|project-health intent"
    return 0
  fi

  # DEBUGGING (intermittent / recurring → debug-deep, not basic systematic-debugging)
  if echo "$P" | grep -qE 'intermittent|sometimes (fails|breaks|works)|flaky|works locally.{0,20}(fails|breaks) in (ci|prod)|cant figure out|already tried'; then
    echo "debug-deep|deep-debug intent"
    return 0
  fi

  # VISUAL IDENTITY (no identity / only a logo / looks generic) → identity-studio, before UI BUILD
  if [ -d "$HOME/.claude/skills/identity-studio" ] && echo "$P" | grep -qE '(sem|falta|(nao|não) tem) (uma |a )?identidade|(so|só) tem (o |a )?logo|(app|site|produto|painel|dashboard|sistema|aplicacao|aplicação|aplicacoes|aplicações).{0,30}(parece (generic|genéric)|cara de ia|feit(o|a) por ia)|(nova|criar|definir|construir) (a |uma )?(identidade|linguagem) visual|identidade visual (tao |tão |bem |nao |não )?(definida|fraca|propria|própria)|(no|lacks?|without|needs?) (a )?(visual|brand) identity|(create|define) (a |the )?(visual|design|brand) language|looks? (generic|ai[- ]made|like ai)|only has a logo|\brebrand|identity-studio'; then
    echo "identity-studio|visual-identity intent (diagnosis, canvas with the owner, ADR, then repaint)"
    return 0
  fi

  # UI BUILD (new page/screen/component)
  if echo "$P" | grep -qE 'build.{0,40}(page|screen|component|dashboard|form|modal|layout|landing|ui)|design and (implement|build|code)|create.{0,30}(page|screen|component|ui)|new ui surface|implement.{0,30}(ui|page|screen|component)|redesign .{0,60}(site|website|frontend|\.com)|improve .{0,40}ui(/ux)?|\bui/ux\b'; then
    echo "repaint|ui-build intent (repaint is the frontend entry point)"
    return 0
  fi

  # RESEARCH/DECISION
  if echo "$P" | grep -qE 'should (we|i) use|x or y|evaluate (using|adopting|switching)|is .{0,30} worth (adopting|using|switching)|library choice|framework choice|research and decide'; then
    echo "research-and-decide|decision-evaluation intent"
    return 0
  fi

  # KNOWLEDGE / RECALL / CAPTURE
  if echo "$P" | grep -qE 'remember (this|that)|save (this|that|where we are)|what did we (decide|do) about|where did we (leave|hit)|catch me up on|recall'; then
    echo "knowledge-loop|knowledge-capture-or-recall intent"
    return 0
  fi

  # NEXT PRIORITY — "what's next" is the operator's dominant real phrasing for this
  # skill (6x in E5 train split), NOT session-bootstrap. Must precede it.
  if echo "$P" | grep -qE "what'?s next\b|what should i (work on|do)( next| now)?\b|continue with the next step"; then
    echo "next-priority|whats-next intent (real-usage)"
    return 0
  fi

  # BACKLOG (audit + plan for a repo)
  if echo "$P" | grep -qE 'build (a |the )?backlog|generate (a )?backlog|find gaps|find .{0,15}opportunit|refactor.{0,15}opportunit|what should i work on|what.{0,20}missing|audit and plan|comprehensive backlog|project audit and plan'; then
    echo "backlog|backlog-builder intent"
    return 0
  fi

  # DECISION (research-and-decide: quick | full | now). Must stay AFTER the KNOWLEDGE
  # branch so "what did we decide about X" still routes to knowledge-loop.
  if echo "$P" | grep -qE '\bdecide\b|make a decision|evaluate options and document|pick between|choose between|stop deliberating|force (a )?decision'; then
    echo "research-and-decide|decision intent (state the mode first: quick, full or now)"
    return 0
  fi

  # TEST SWEEP (fix-the-suite --conservative; test-sweep folded in 2026-10-07)
  if echo "$P" | grep -qE 'test sweep|clean up tests end-to-end|improve test quality|test quality pipeline|run a full test pass'; then
    echo "fix-the-suite|test-quality-improvement intent (use --conservative mode)"
    return 0
  fi

  # PLAN TO ISSUES (convert plan file to GitHub issues)
  if echo "$P" | grep -qE 'convert plan to issues|create issues from plan|open issues for each task|plan to issues|issues from backlog'; then
    echo "plan-to-issues|plan-file-to-github intent"
    return 0
  fi

  # REPO STATE SNAPSHOT (capture current repo state)
  if echo "$P" | grep -qE 'snapshot.{0,20}(repo|state)|what changed.{0,20}(this session|since)|state diff'; then
    echo "repo-state-snapshot|repo-state-capture intent"
    return 0
  fi

  # HOOK EFFECTIVENESS (audit wired hooks)
  if echo "$P" | grep -qE 'hook .{0,20}(effectiveness|audit|broken|failing|review)|check (my |the )?hooks|wired hooks'; then
    echo "hook-effectiveness|hook-audit intent"
    return 0
  fi

  # SKILL EFFECTIVENESS AUDIT (scan for skill bail-outs)
  if echo "$P" | grep -qE 'skill .{0,20}(effectiveness|audit|failing|didnt (work|deliver))|why did (the )?skill|skill.{0,20}(failed|bail|didnt)'; then
    echo "skill-effectiveness-audit|skill-health-audit intent"
    return 0
  fi

  # CODE REVIEW (individual skill — senior-QA reviewer). High-precision: must name
  # code/diff/pr/module as the review target so it never shadows "audit the repo"
  # (audit-deep), "review the plan/design" (not code), or merge/verify intents above.
  if echo "$P" | grep -qE '\bcode[- ]?review\b|review (this|my|the|these) (code|change|changes|diff|pr|pull request|module|file|files|function|class|component)|(can|could|would) you review (this|my|the)|critique (this|my|the) (code|change|changes|diff|module)|look over (this|my|the) (code|change|changes|diff)|review my (code|changes|work|diff)|review .{0,25}(open )?(prs\b|pull requests)'; then
    echo "code-review|code-review intent"
    return 0
  fi

  # ── Individual skills (non-composite). High-precision triggers, kept AFTER all
  #    composite matchers and BEFORE the broad scope-and-execute / parallel-phases
  #    catch-alls below, so a composite always wins when both could fit. ──

  # ADR / DECISION RECORD
  if echo "$P" | grep -qE 'write (an |the )?adr|create (an |the )?adr|document (this|the|our) decision|record (this|the|our) decision|capture [a-z ]{0,15}decision|architecture decision record'; then
    echo "adr-write|adr-capture intent"; return 0
  fi

  # PERFORMANCE
  if echo "$P" | grep -qE 'performance audit|profile (this|the)[a-z ]{0,20}(code|function|endpoint|query|route)|find [a-z ]{0,15}(bottleneck|hot path)|why is [a-z ]{0,20}slow|optimi[sz]e [a-z ]{0,15}performance'; then
    echo "performance-audit|performance intent"; return 0
  fi

  # CONFIG DRIFT
  if echo "$P" | grep -qE 'config(uration)? drift|gates? (drift|mismatch|conflict)|coverage threshold (conflict|mismatch|drift)'; then
    echo "config-drift-detect|config-drift intent"; return 0
  fi

  # SESSION CLOSE (knowledge-loop close mode). Must precede handoff and ship so
  # "wrap up and ship it" routes here, not to merge-confidently.
  if echo "$P" | grep -qE 'wrap (it |things )?up *$|wrap up (the |this |my )?(session|day|work)|wrap up and (ship|push|commit)|sign off|save and stop|close (the |this )?session|end (the |this )?session|done for the day'; then
    echo "knowledge-loop|close-mode intent (add --ship if the user says ship, commit or push)"
    return 0
  fi

  # HANDOFF
  if echo "$P" | grep -qE 'hand ?off|save [a-z ]{0,15}(context|state) for (next|later)|context for next session'; then
    echo "handoff|session-handoff intent"; return 0
  fi

  # PARALLEL PHASED EXECUTION (specific — must come before scope-and-execute)
  if echo "$P" | grep -qE 'execute (the |this )?(plan|backlog)|work through (all |the |these )?(tasks|phases|issues)|dispatch (agents|subagents) (per |for each )(task|phase|issue)|parallelize (this |the )(plan|backlog|tasks|phases)|fan out (per |for each )(task|issue|phase)|run (all |these )?phases (in parallel|simultaneously)|tackle (all |these )?phases in parallel|swarm (over|on)|smart(ly)? dispatch.{0,15}(agents|subagents)|phases and tasks .{0,20}(clearly|laid out)'; then
    echo "parallel-phases|phased-plan-execution intent"
    return 0
  fi

  # --- FREQUENT-SKILL HINTS (2026-07-02 E5 refresh — patterns derived from 69 real
  # train-split prompts in rag-index experiments/e5-skill-router; test split held out) ---
  if echo "$P" | grep -qE '^ *ship it *$|commit and ship|\bship (this|it)\b'; then
    echo "merge-confidently|merge intent (use --open if no PR exists; 'commit and ship' always --open)"
    return 0
  fi
  if echo "$P" | grep -qE 'run the app(lication)?\b.{0,20}\b(dev|local)'; then
    echo "run|run-app intent (real-usage)"
    return 0
  fi
  if echo "$P" | grep -qE '\bscope (it|this)\b'; then
    echo "plan|scope-request intent (real-usage)"
    return 0
  fi
  if echo "$P" | grep -qE '\bbacklog\b'; then
    echo "backlog|backlog intent (real-usage)"
    return 0
  fi

  return 1
}

# Explicit /skill-name mentioned in prose (strongest signal — user named the skill).
# Verify the dir exists in the canonical catalog; skip URL/path lookalikes via the
# leading-space-or-start anchor. (2026-07-02 E5 refresh.)
slashref=$(printf '%s' "$P" | grep -oE '(^|[[:space:]])/[a-z][a-z0-9-]{2,40}\b' | head -1 | tr -d ' /')
if [ -n "$slashref" ] && [ -d "$HOME/.claude/skills/$slashref" ]; then
  jq -n --arg c "$slashref" \
    '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": (" Skill match: /\($c) — explicitly named in the prompt. Invoke the /\($c) skill.")}}'
  exit 0
fi

result=$(match_composite)
[ -z "$result" ] && exit 0

composite=$(printf '%s' "$result" | cut -d'|' -f1)
reason=$(printf '%s' "$result" | cut -d'|' -f2)

# Individual (non-composite) skills routed by this hook. They get a plain
# "invoke this skill" hint — not the composite "don't run sub-skills" phrasing.
case "$composite" in
  code-review)
    jq -n --arg c "$composite" --arg r "$reason" \
      '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": (" Skill match: /\($c) — \($r). Invoke the /\($c) skill (senior-QA reviewer). Default = chat report; only post to a PR with an explicit --pr N --comment.")}}'
    exit 0
    ;;
  adr-write|performance-audit|config-drift-detect|handoff|next-priority|repaint|run|plan|backlog)
    jq -n --arg c "$composite" --arg r "$reason" \
      '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": (" Skill match: /\($c) — \($r). Invoke the /\($c) skill.")}}'
    exit 0
    ;;
esac

# Emit the hint as additionalContext so the model sees it. Claude reads this and is biased toward invoking the composite.
jq -n --arg c "$composite" --arg r "$reason" \
  '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": ("🎯 Composite match: /\($c) — \($r). Per skill-authoring standard (Trigger map) (composite-first principle), invoke /\($c) instead of running its sub-skills individually.")}}'

exit 0
