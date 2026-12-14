#!/usr/bin/env bash
# Catalog drift-guard (CI-safe, self-contained) — ADR-0042.
# Fails the build if index.html's DISPLAYED counts disagree with the actual
# SKILLS/AGENTS array lengths or category count. This is the failure mode that
# bit us 2026-06-26 (showed 270 / "162 skills across 22 categories" / 40 agents
# against arrays of 259 / 24 / 39). Runs in GitHub Actions — no local canonical
# needed. For the "page lists a deleted skill" check, see check-catalog-canonical.sh
# (local-only; needs ~/.claude/skills).
set -euo pipefail
HTML="${1:-index.html}"

arr_len() { awk "/const $1 = \[/{f=1} f{print} /^];/{if(f) exit}" "$HTML" | rg -c "^[[:space:]]*\{[[:space:]]*name:"; }
SKILLS=$(arr_len SKILLS)
AGENTS=$(arr_len AGENTS)
CATS=$(awk '/const SKILLS = \[/{f=1} f{print} /^];/{if(f) exit}' "$HTML" | rg -o "cat: '[a-z-]+" | sort -u | wc -l | tr -d ' ')

TC_SKILLS=$(rg -o 'tc-skills">[0-9]+' "$HTML" | rg -o '[0-9]+' | head -1)
TC_AGENTS=$(rg -o 'tc-agents">[0-9]+' "$HTML" | rg -o '[0-9]+' | head -1)
GRID=$(rg -o '[0-9]+ skills across [0-9]+ categories' "$HTML" | head -1)
GRID_SKILLS=$(printf '%s' "$GRID" | rg -o '^[0-9]+')
GRID_CATS=$(printf '%s' "$GRID" | rg -o 'across [0-9]+' | rg -o '[0-9]+')

fail=0
chk() { # label displayed actual
  if [ "$2" != "$3" ]; then echo "FAIL: $1 shows $2 but actual is $3"; fail=1; fi
}
chk "skills tab-count"      "${TC_SKILLS:-?}"  "$SKILLS"
chk "grid-sub skills"       "${GRID_SKILLS:-?}" "$SKILLS"
chk "grid-sub categories"   "${GRID_CATS:-?}"   "$CATS"
chk "agents tab-count"      "${TC_AGENTS:-?}"   "$AGENTS"

# g-stat-num "Skills ativas" tiles (id=st-skills) + hero prose count — display
# spots the checks above didn't cover, so they drifted to a stale value (50)
# while CI stayed green. Now gated against the SKILLS array like the rest.
while IFS= read -r v; do
  chk "st-skills stat tile" "$v" "$SKILLS"
done < <(rg -o 'st-skills">[0-9]+' "$HTML" | rg -o '[0-9]+')
PROSE_SKILLS=$(rg -o 'conectado: [0-9]+ <strong>skills' "$HTML" | rg -o '[0-9]+' | head -1)
chk "hero prose skills"     "${PROSE_SKILLS:-?}" "$SKILLS"

# Marketing-copy counts — meta description, og/twitter description, JSON-LD and
# the install-demo line ("N skills + M agents ...", EN and PT) all state the skill
# count in prose. They drifted (52 shown vs 51 actual) while the checks above stayed
# green, so each occurrence is gated against the SKILLS array too.
while IFS= read -r v; do
  chk "meta/og/twitter/JSON-LD skills" "$v" "$SKILLS"
done < <(rg -o '[0-9]+ skills, composites' "$HTML" | rg -o '^[0-9]+')
while IFS= read -r v; do
  chk "install-demo skills" "$v" "$SKILLS"
done < <(rg -o '✓ [0-9]+ skills \+ [0-9]+ agent' "$HTML" | rg -o '^✓ [0-9]+' | rg -o '[0-9]+')
while IFS= read -r v; do
  chk "install-demo agents" "$v" "$AGENTS"
done < <(rg -o '✓ [0-9]+ skills \+ [0-9]+ agent' "$HTML" | rg -o '\+ [0-9]+' | rg -o '[0-9]+')

if [ "$fail" = 0 ]; then
  echo "catalog counts consistent: $SKILLS skills, $AGENTS agents, $CATS categories"
fi

# Skill-count guardrail — prevents skill bloat from truncating Claude Code's
# skill listing (skillListingBudgetFraction in ~/.claude/settings.json).
# ~/.codex/skills and ~/.claude/skills both symlink to ~/.agents/skills.
check_skill_count() {
  local dirs=( "$HOME/.agents/skills" "$HOME/.codex/skills" "$HOME/.claude/skills" )
  local count=0
  for d in "${dirs[@]}"; do
    if [ -d "$d" ]; then
      local n
      n=$(fd -L -t f '^SKILL\.md$' "$d" 2>/dev/null | wc -l | tr -d ' ')
      if [ "$n" -gt "$count" ]; then count=$n; fi
      break
    fi
  done
  if [ "$count" -gt 350 ]; then
    echo "FAIL: skill count $count exceeds 350 — run skill-maintainer to prune duplicates, or raise skillListingBudgetFraction"
    fail=1
  elif [ "$count" -gt 250 ]; then
    echo "WARN: skill count $count exceeds 250 — consider pruning duplicates or raising skillListingBudgetFraction"
  else
    echo "skill count $count within guardrail (warn>250, fail>350)"
  fi
}
check_skill_count

# Per-skill eval coverage — non-blocking. Skills carrying eval fixtures
# (<skill>/evals/*.json, skill-creator format) get regression-tested; the rest
# are unrated. Warn only, never fail: coverage grows incrementally.
eval_cov=$(fd -t d '^evals$' claude/skills 2>/dev/null | wc -l | tr -d ' ')
skill_cov=$(fd -t f '^SKILL\.md$' claude/skills 2>/dev/null | wc -l | tr -d ' ')
echo "eval coverage: $eval_cov/$skill_cov curated skills have eval fixtures (WARN only)"

# SKILLS array vs actual claude/skills/ folder count — non-blocking (F-004,
# ROI backlog 2026-08-02). The two metrics are allowed to diverge (curation
# freeze, ADR 0002: publish on-demand only, not automatic), so this warns
# rather than fails; it just makes the drift visible instead of silent.
folder_cov=$(find claude/skills -maxdepth 1 -mindepth 1 -type d -not -name '.archive' -not -name '.git' 2>/dev/null | wc -l | tr -d ' ')
if [ "$folder_cov" != "$SKILLS" ]; then
  echo "WARN: index.html SKILLS array has $SKILLS entries but claude/skills/ has $folder_cov folders — see ADR 0002 (curation freeze) for whether the gap is intentional"
fi

exit "$fail"
