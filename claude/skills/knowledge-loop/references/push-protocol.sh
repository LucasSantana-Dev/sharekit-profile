#!/bin/bash
# Push to knowledge-brain after memory or graph change (phase5-routing.md)
#
# Usage: push-protocol.sh [project-memory-dir] [project-name]
#   With no args, the memory dir is derived from the current directory the same
#   way Claude Code names it (~/.claude/projects/<cwd, non-alphanumerics as ->/memory;
#   a git worktree maps to its main checkout) and the project name is that
#   checkout's basename. Spaces broke the old ": \ / ." rule (seen 2026-12-03).
#
# Where the brain is and how it is pushed come from brain-path.sh:
#   direct (local default): commit on the clone's branch and push it.
#   pr (cloud default):     commit on chore/brain-sync-<project>-<utc stamp> cut from
#                           origin/<default>, push that branch, open a pull request
#                           with `gh api` and squash-merge it (BRAIN_PR_MERGE=0 leaves
#                           it open). A cloud clone is a detached HEAD and pushes to
#                           the default branch are refused there, so direct mode
#                           cannot work in a cloud session.
#
# Cloud sessions have no ~/.claude/projects memory: export the project memory
# (memory tools) into a directory first and pass it as the first argument.
#
# Why the copy step: the brain only receives what is already inside
# $BRAIN/memory. Per-project memory lives in ~/.claude/projects/<slug>/memory,
# and nothing copied it over, so a session that only wrote project memory got
# "nothing to push" while its notes stayed on this machine (seen 2026-11-09).

set -e  # fail loud

# shellcheck source=brain-path.sh
. "$(dirname "$0")/brain-path.sh"

# Mount guard (standards/knowledge-brain.md §1): fail loud, never silent.
if [ ! -d "$BRAIN/.git" ]; then
  echo "BLOCKED: knowledge-brain unreachable at $BRAIN. Skip push." >&2
  exit 1
fi

case "$BRAIN_PUSH_MODE" in
  direct|pr) ;;
  *) echo "BLOCKED: BRAIN_PUSH_MODE must be direct or pr, got '$BRAIN_PUSH_MODE'." >&2; exit 1 ;;
esac

if [ -n "$1" ]; then
  PROJ_MEM="$1"
else
  # A git worktree shares the main checkout's memory, as Claude Code does.
  common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  case "$common" in */.git) ROOT="${common%/.git}" ;; *) ROOT="$(pwd)" ;; esac
  cwd_win="$(cd "$ROOT" && (pwd -W 2>/dev/null || pwd))"
  # Claude Code turns every non-alphanumeric char (space included) into "-".
  slug="$(printf '%s' "$cwd_win" | sed 's#[^A-Za-z0-9]#-#g')"
  PROJ_MEM="$HOME/.claude/projects/$slug/memory"
fi
PROJ_NAME="${2:-$(basename "${ROOT:-$(pwd)}")}"
INDEX="$BRAIN/memory/INDEX_${PROJ_NAME}.md"

# --- PR mode: start from the remote default branch -----------------------------
# Done before the copy so the copied files land on the new branch. A dirty tree
# would be carried over or refuse the checkout, so require a clean one.
if [ "$BRAIN_PUSH_MODE" = pr ]; then
  if [ -n "$(git -C "$BRAIN" status --porcelain)" ]; then
    echo "BLOCKED: $BRAIN has uncommitted changes; PR mode needs a clean clone. Nothing was pushed." >&2
    exit 1
  fi
  BASE="$(git -C "$BRAIN" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')"
  BASE="${BASE:-main}"
  git -C "$BRAIN" fetch -q origin "$BASE" || {
    echo "BLOCKED: git fetch origin $BASE failed, nothing was pushed." >&2
    exit 1
  }
  SYNC_BRANCH="chore/brain-sync-$(printf '%s' "$PROJ_NAME" | tr -c 'A-Za-z0-9._-' '-')-$(date -u +%Y%m%d%H%M%S)"
  git -C "$BRAIN" checkout -q -B "$SYNC_BRANCH" FETCH_HEAD
fi

# --- Copy this project's memory into the brain -------------------------------
# Same name, different content. The brain's consolidation job edits brain copies
# in place (valid_to:/superseded_by: lines, or a whole frontmatter on top), and
# each run used to block the next push on every note it touched (29 notes of
# <project-a> on 2026-12-07, resolved by hand). collision.py tells those apart:
#   brain_meta     brain is newer: copy it back to the project, never the reverse
#   project_newer  both carry modified: and the project's is later: copy as usual
#   conflict       what this guard always did: overwrite only our own earlier
#                  copy (listed in INDEX_<project>.md), block on anything else
# A missing python3 or a crash counts as conflict, so the old guard still holds.
RESOLVER="$(cd "$(dirname "$0")" && pwd)/collision.py"
TAB=$'\t'  # collision.py prints "<verdict><TAB><reason>"

if [ -d "$PROJ_MEM" ] && [ -d "$BRAIN/memory" ]; then
  copiados=0
  do_brain=0
  bloqueados=""
  for f in "$PROJ_MEM"/*.md; do
    [ -e "$f" ] || continue
    n="$(basename "$f")"
    [ "$n" = "MEMORY.md" ] && continue
    alvo="$BRAIN/memory/$n"
    if [ -e "$alvo" ] && ! cmp -s "$f" "$alvo"; then
      veredito="$(python3 "$RESOLVER" "$f" "$alvo" 2>/dev/null)" || veredito="conflict${TAB}collision.py failed"
      motivo="${veredito#*"$TAB"}"
      case "${veredito%%"$TAB"*}" in
        brain_meta)
          cp "$alvo" "$f"
          do_brain=$((do_brain + 1))
          echo "knowledge-brain: $n: brain to project ($motivo)"
          continue ;;
        project_newer)
          echo "knowledge-brain: $n: project to brain ($motivo)" ;;
        *)
          if ! { [ -e "$INDEX" ] && grep -qF "${n%.md}" "$INDEX"; }; then
            bloqueados="${bloqueados}  $n: $motivo
"
            continue
          fi
          echo "knowledge-brain: $n: in $(basename "$INDEX"), overwriting the brain copy ($motivo)" ;;
      esac
    fi
    cmp -s "$f" "$alvo" 2>/dev/null || { cp "$f" "$alvo"; copiados=$((copiados + 1)); }
  done
  if [ "$do_brain" -gt 0 ]; then
    echo "knowledge-brain: $do_brain nota(s) trazida(s) do brain para $PROJ_MEM (metadados da consolidação); commite-as no projeto se a pasta é versionada"
  fi
  if [ -n "$bloqueados" ]; then
    printf 'BLOCKED: these notes already exist in the brain with other content and are not in %s; rename them in %s or resolve by hand. Nothing was pushed.\n%s' \
      "$(basename "$INDEX")" "$PROJ_MEM" "$bloqueados" >&2
    # PR mode: leave the clone clean, or the next run refuses it as dirty.
    [ "$BRAIN_PUSH_MODE" = pr ] && { git -C "$BRAIN" checkout -q -- memory 2>/dev/null || true; }
    exit 1
  fi
  # The project index becomes INDEX_<project>.md, the brain's convention.
  if [ -e "$PROJ_MEM/MEMORY.md" ]; then
    { printf '# %s\n\nCopied from the project memory index by push-protocol.sh.\n\n' "$PROJ_NAME"
      cat "$PROJ_MEM/MEMORY.md"
      # Another machine may push the same project: keep its index lines whose
      # note is in the brain and not listed here (an overwrite dropped 30, 2026-12-03).
      if [ -e "$INDEX" ]; then
        awk -v dir="$BRAIN/memory/" 'NR==FNR { if (match($0, /\]\([^)]*\.md\)/)) seen[substr($0, RSTART+2, RLENGTH-3)]=1; next }
          /^- \[/ && match($0, /\]\([^)]*\.md\)/) { f=substr($0, RSTART+2, RLENGTH-3)
            if (!(f in seen) && (getline _ < (dir f)) > 0) { print; close(dir f) } }' \
          "$PROJ_MEM/MEMORY.md" "$INDEX"
      fi; } > "$INDEX.tmp"
    if cmp -s "$INDEX.tmp" "$INDEX" 2>/dev/null; then rm "$INDEX.tmp"; else mv "$INDEX.tmp" "$INDEX"; fi
    # Link the index from the brain's root index once.
    if [ -e "$BRAIN/memory/MEMORY.md" ] && ! grep -q "(INDEX_${PROJ_NAME}.md)" "$BRAIN/memory/MEMORY.md"; then
      printf -- '- [%s: índice](INDEX_%s.md) · memórias do projeto, copiadas pelo push-protocol\n' \
        "$PROJ_NAME" "$PROJ_NAME" >> "$BRAIN/memory/MEMORY.md"
    fi
  fi
  echo "knowledge-brain: $copiados nota(s) de $PROJ_NAME copiada(s)"
else
  echo "knowledge-brain: sem memória de projeto em $PROJ_MEM, só o que já está no brain"
fi

# --- Stage, commit, push -------------------------------------------------------
# Stage one pathspec at a time, and only the ones that exist: `git add memory/
# graphs/` is all-or-nothing and, with stderr hidden, looked like "nothing to
# push" (measured 2026-09-16). Never swallow git's stderr here.
staged_algo=0
for alvo in memory graphs; do
  [ -e "$BRAIN/$alvo" ] || continue
  git -C "$BRAIN" add "$alvo" || {
    echo "BLOCKED: git add falhou em $alvo, nada foi enviado." >&2
    exit 1
  }
  staged_algo=1
done

if [ "$staged_algo" -eq 0 ]; then
  echo "BLOCKED: nem memory/ nem graphs/ existem em $BRAIN, nada a enviar." >&2
  exit 1
fi

if git -C "$BRAIN" diff --cached --quiet; then
  echo "knowledge-brain: nothing to push"
  exit 0
fi

n=$(git -C "$BRAIN" diff --cached --name-only | wc -l | tr -d ' ')
MSG="chore: knowledge-brain sync from ${PROJ_NAME} session"
git -C "$BRAIN" commit -q -m "$MSG"

if [ "$BRAIN_PUSH_MODE" = direct ]; then
  git -C "$BRAIN" push -q
  echo "knowledge-brain pushed: $n arquivo(s), commit $(git -C "$BRAIN" rev-parse --short HEAD)"
  exit 0
fi

# --- PR mode: push the branch, open and merge the PR ---------------------------
git -C "$BRAIN" push -q -u origin "$SYNC_BRANCH" || {
  echo "BLOCKED: brain push failed (branch $SYNC_BRANCH). Nothing reached the remote." >&2
  exit 1
}
echo "knowledge-brain branch pushed: $SYNC_BRANCH, $n arquivo(s), commit $(git -C "$BRAIN" rev-parse --short HEAD)"

REPO="$(git -C "$BRAIN" remote get-url origin | sed -E 's#\.git$##; s#^.*[:/]([^/]+/[^/]+)$#\1#')"
if ! command -v gh >/dev/null 2>&1; then
  echo "BRAIN_PR_TODO: open a PR on $REPO from $SYNC_BRANCH into $BASE (gh not installed)."
  exit 0
fi
PR_NUM="$(gh api "repos/$REPO/pulls" -f title="$MSG" -f head="$SYNC_BRANCH" -f base="$BASE" \
  -f body="Memory sync from the ${PROJ_NAME} session ($n file(s))." --jq .number)" || {
  echo "BRAIN_PR_TODO: branch $SYNC_BRANCH is pushed, but opening the PR failed; open it on $REPO." >&2
  exit 1
}
echo "knowledge-brain PR: https://github.com/$REPO/pull/$PR_NUM"

if [ "${BRAIN_PR_MERGE:-1}" = 1 ]; then
  if gh api -X PUT "repos/$REPO/pulls/$PR_NUM/merge" -f merge_method=squash -f commit_title="$MSG (#$PR_NUM)" >/dev/null; then
    gh api -X DELETE "repos/$REPO/git/refs/heads/$SYNC_BRANCH" >/dev/null 2>&1 || true
    echo "knowledge-brain PR #$PR_NUM merged into $BASE"
  else
    echo "BRAIN_PR_TODO: PR #$PR_NUM is open but the merge failed; merge it on $REPO." >&2
    exit 1
  fi
fi
