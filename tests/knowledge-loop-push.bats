#!/usr/bin/env bats
# tests for claude/skills/knowledge-loop/references/{brain-path,mount-guard,push-protocol}.sh
# Push tests pin KNOWLEDGE_BRAIN_DIR: cloud discovery also looks at /home/user/knowledge-brain,
# and a test must never reach a real clone (it would push a branch to the real remote).

setup() {
  export REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  REFS="$REPO_ROOT/claude/skills/knowledge-loop/references"
  T="$BATS_TEST_TMPDIR/kl-$$"
  mkdir -p "$T/bin" "$T/mem" "$T/work"
  export GIT_AUTHOR_NAME="User A" GIT_AUTHOR_EMAIL="a@example.com"
  export GIT_COMMITTER_NAME="User A" GIT_COMMITTER_EMAIL="a@example.com"
  git init -q --bare -b main "$T/remote.git"
  git clone -q "$T/remote.git" "$T/seed" 2>/dev/null
  mkdir -p "$T/seed/memory"
  printf '# Brain\n' > "$T/seed/memory/MEMORY.md"
  git -C "$T/seed" add memory && git -C "$T/seed" commit -q -m init && git -C "$T/seed" push -q origin main
  git clone -q "$T/remote.git" "$T/work/knowledge-brain"
  git -C "$T/work/knowledge-brain" checkout -q --detach   # cloud clones are detached
  printf -- '---\nname: note-a\n---\nbody\n' > "$T/mem/note-a.md"
  printf -- '- [[note-a]]\n' > "$T/mem/MEMORY.md"
  # Fake gh: records calls, returns PR 7.
  cat > "$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >> "$T/gh.log"
case "\$*" in *pulls\ *|*/pulls\ -f*) echo 7 ;; esac
EOF
  chmod +x "$T/bin/gh"
  export PATH="$T/bin:$PATH"
  unset KNOWLEDGE_BRAIN_DIR BRAIN_PUSH_MODE DEV_ROOT
  export HOME="$T/home"; mkdir -p "$HOME"
}

@test "mount-guard: local without a clone is BLOCKED" {
  CLAUDE_CODE_REMOTE= run bash "$REFS/mount-guard.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"external disk"* ]]
}

@test "mount-guard: cloud finds the sibling clone and notes RAG is local-only" {
  cd "$T/work"
  CLAUDE_CODE_REMOTE=true run bash "$REFS/mount-guard.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RAG index is local-only"* ]]
}

@test "push-protocol: cloud defaults to PR mode, never pushes to main" {
  cd "$T/work"
  KNOWLEDGE_BRAIN_DIR="$T/work/knowledge-brain" CLAUDE_CODE_REMOTE=true run bash "$REFS/push-protocol.sh" "$T/mem" myproj
  [ "$status" -eq 0 ]
  [[ "$output" == *"branch pushed: chore/brain-sync-myproj-"* ]]
  [[ "$output" == *"PR #7 merged"* ]]
  # main on the remote is untouched; the sync branch carries the note and the index.
  [ "$(git -C "$T/remote.git" log --oneline main | wc -l)" -eq 1 ]
  br="$(git -C "$T/remote.git" for-each-ref --format='%(refname:short)' refs/heads/chore)"
  git -C "$T/remote.git" show "$br:memory/note-a.md" | grep -q body
  git -C "$T/remote.git" show "$br:memory/INDEX_myproj.md" | grep -q 'note-a'
  grep -q 'pulls -f title=' "$T/gh.log"
}

@test "push-protocol: KNOWLEDGE_BRAIN_DIR + direct mode pushes the current branch" {
  git -C "$T/work/knowledge-brain" checkout -q main
  KNOWLEDGE_BRAIN_DIR="$T/work/knowledge-brain" BRAIN_PUSH_MODE=direct CLAUDE_CODE_REMOTE= \
    run bash "$REFS/push-protocol.sh" "$T/mem" myproj
  [ "$status" -eq 0 ]
  [ "$(git -C "$T/remote.git" log --oneline main | wc -l)" -eq 2 ]
  [ ! -e "$T/gh.log" ]
}

@test "push-protocol: PR mode refuses a dirty clone" {
  echo x > "$T/work/knowledge-brain/stray.txt"
  cd "$T/work"
  KNOWLEDGE_BRAIN_DIR="$T/work/knowledge-brain" CLAUDE_CODE_REMOTE=true run bash "$REFS/push-protocol.sh" "$T/mem" myproj
  [ "$status" -eq 1 ]
  [[ "$output" == *"uncommitted changes"* ]]
}

@test "push-protocol: nothing new exits clean without a PR" {
  cd "$T/work"
  KNOWLEDGE_BRAIN_DIR="$T/work/knowledge-brain" CLAUDE_CODE_REMOTE=true run bash "$REFS/push-protocol.sh" "$T/empty-dir" myproj
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to push"* ]]
  [ ! -e "$T/gh.log" ]
}
