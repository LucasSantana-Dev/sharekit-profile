#!/usr/bin/env bats
# Exercise the shipped SessionStart wiring with two isolated settings roots.

setup() {
  REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export CLAUDE_PLUGIN_ROOT="$REPO_ROOT/claude"
  export SHAREKIT_OPERATOR_POLICY=on
  unset CLAUDE_CONFIG_DIR
  mkdir -p "$HOME/.claude"
  ALT="$BATS_TEST_TMPDIR/alternate config"
  mkdir -p "$ALT"
  cmd="$(jq -r '.hooks.SessionStart[].hooks[].command | select(contains("/adhd-session-start.sh"))' "$REPO_ROOT/claude/hooks/hooks.json")"
  [ -n "$cmd" ]
}

installed_settings() {
  jq '{hooks: {SessionStart: [.hooks.SessionStart[] | select(any(.hooks[]; .command | contains("/adhd-session-start.sh")))]}}' "$REPO_ROOT/claude/settings.json" > "$1/settings.json"
}

plugin_hook() {
  printf '{"source":"startup"}' | /bin/bash -c "$cmd"
}

@test "adhd SessionStart: an inactive default config does not suppress the plugin" {
  installed_settings "$HOME/.claude"
  export CLAUDE_CONFIG_DIR="$ALT"
  printf '{}\n' > "$ALT/settings.json"
  run plugin_hook
  [ "$status" -eq 0 ]
  [ -n "$output" ]
  printf '%s' "$output" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart" and (.hookSpecificOutput.additionalContext | contains("ADHD mode is ON"))'
}

@test "adhd SessionStart: active alternate installed hook suppresses a duplicate plugin" {
  export CLAUDE_CONFIG_DIR="$ALT"
  # Simulate an installed hook command under the alternate root, not ~/.claude.
  installed_settings "$ALT"
  jq --arg command "bash \"$ALT/hooks/adhd-session-start.sh\"" '.hooks.SessionStart[0].hooks[0].command = $command' "$ALT/settings.json" > "$ALT/settings.tmp"
  mv "$ALT/settings.tmp" "$ALT/settings.json"
  mkdir -p "$ALT/hooks" "$ALT/skills/i-have-adhd"
  cp "$REPO_ROOT/claude/hooks/adhd-session-start.sh" "$REPO_ROOT/claude/hooks/policy-mode.sh" "$ALT/hooks/"
  cp "$REPO_ROOT/claude/skills/i-have-adhd/SKILL.md" "$ALT/skills/i-have-adhd/"
  run plugin_hook
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # The active installed copy still supplies the rules, without a second injection.
  cmd="$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$ALT/settings.json")"
  unset CLAUDE_PLUGIN_ROOT
  run plugin_hook
  [ "$status" -eq 0 ]
  printf '%s' "$output" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart" and (.hookSpecificOutput.additionalContext | contains("ADHD mode is ON"))'
}

@test "adhd SessionStart: deduplication still works in the default root" {
  installed_settings "$HOME/.claude"
  run plugin_hook
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "adhd SessionStart: plugin loads rules without an installed hook" {
  run plugin_hook
  [ "$status" -eq 0 ]
  [ -n "$output" ]
  printf '%s' "$output" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart" and (.hookSpecificOutput.additionalContext | contains("ADHD mode is ON"))'
}

@test "adhd SessionStart: the injected rules stay short and complete" {
  run plugin_hook
  [ "$status" -eq 0 ]
  rules="$(printf '%s' "$output" | jq -r '.hookSpecificOutput.additionalContext')"
  [ "${#rules}" -le 2600 ]
  [ "$(printf '%s\n' "$rules" | grep -cE '^[0-9]+\. ')" -eq 10 ]
}
