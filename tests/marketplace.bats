#!/usr/bin/env bats
# tests/marketplace.bats - Drift-guard tests for .claude-plugin/marketplace.json
# Pattern mirrors scripts/check-catalog.sh: the marketplace manifest must stay
# in sync with the curated-*.txt lists and the paths it references.

setup() {
  export REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  export TEST_TMP="$BATS_TEST_TMPDIR/marketplace-$$"
  mkdir -p "$TEST_TMP"
}

# Build a minimal fake repo root that the script can validate.
mk_fixture() { # $1 = fixture root
  mkdir -p "$1/.claude-plugin" "$1/claude/skills/demo-skill" "$1/claude/hooks"
  touch "$1/claude/hooks/demo-hook.sh"
  printf '{"hooks":{}}\n' > "$1/claude/hooks/hooks.json"
  printf 'demo-skill\n' > "$1/curated-skills.txt"
  printf 'demo-hook.sh\nhooks.json\n' > "$1/curated-hooks.txt"
  printf '[profile]\nversion = "1.0.0"\n' > "$1/sharekit.toml"
  cat > "$1/.claude-plugin/marketplace.json" <<'EOF'
{
  "name": "fixture",
  "owner": { "name": "Test" },
  "plugins": [
    {
      "name": "core-skills",
      "source": "./claude/skills",
      "skills": ["./"],
      "description": "Fixture skills plugin",
      "version": "1.0.0"
    },
    {
      "name": "sharekit",
      "source": "./claude",
      "description": "Fixture full plugin",
      "version": "1.0.0"
    }
  ]
}
EOF
}

@test "marketplace.json exists and parses" {
  [ -f "$REPO_ROOT/.claude-plugin/marketplace.json" ]
  python3 -m json.tool "$REPO_ROOT/.claude-plugin/marketplace.json" >/dev/null
}

@test "check-marketplace: repo marketplace passes" {
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" 2>&1 )
  [ $? -eq 0 ]
  [[ "$result" == *"marketplace checks passed"* ]]
}

@test "check-marketplace: valid fixture passes" {
  mk_fixture "$TEST_TMP/ok"
  bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/ok"
  [ $? -eq 0 ]
}

@test "check-marketplace: curated entry missing from source dir fails" {
  mk_fixture "$TEST_TMP/drift"
  printf 'ghost-skill\n' >> "$TEST_TMP/drift/curated-skills.txt"
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/drift" 2>&1 || true )
  [[ "$result" == *"FAIL"* ]]
  [[ "$result" == *"ghost-skill"* ]]
}

@test "check-marketplace: curated list with no covering plugin fails" {
  mk_fixture "$TEST_TMP/noplugin"
  python3 - "$TEST_TMP/noplugin/.claude-plugin/marketplace.json" <<'EOF'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
data["plugins"] = [pl for pl in data["plugins"] if pl["source"] != "./claude"]
json.dump(data, open(p, "w"))
EOF
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/noplugin" 2>&1 || true )
  [[ "$result" == *"FAIL"* ]]
  [[ "$result" == *"curated-hooks.txt has no marketplace plugin"* ]]
}

@test "check-marketplace: plugin missing description fails" {
  mk_fixture "$TEST_TMP/nodesc"
  python3 - "$TEST_TMP/nodesc/.claude-plugin/marketplace.json" <<'EOF'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
del data["plugins"][0]["description"]
json.dump(data, open(p, "w"))
EOF
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/nodesc" 2>&1 || true )
  [[ "$result" == *"missing description"* ]]
}

@test "check-marketplace: source not starting with ./ fails" {
  mk_fixture "$TEST_TMP/badsource"
  python3 - "$TEST_TMP/badsource/.claude-plugin/marketplace.json" <<'EOF'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
data["plugins"][0]["source"] = {"source": "github", "repo": "x/y"}
json.dump(data, open(p, "w"))
EOF
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/badsource" 2>&1 || true )
  [[ "$result" == *"must be a relative path starting with ./"* ]]
}

@test "check-marketplace: source path that does not exist fails" {
  mk_fixture "$TEST_TMP/missing"
  python3 - "$TEST_TMP/missing/.claude-plugin/marketplace.json" <<'EOF'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
data["plugins"][0]["source"] = "./claude/nonexistent"
json.dump(data, open(p, "w"))
EOF
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/missing" 2>&1 || true )
  [[ "$result" == *"does not exist"* ]]
}

teardown() {
  if [[ -d "$TEST_TMP" ]]; then
    rm -rf "$TEST_TMP" 2>/dev/null || true
  fi
}

@test "check-marketplace: channel version mismatch fails" {
  mk_fixture "$TEST_TMP/channel-bad"
  python3 - "$TEST_TMP/channel-bad/.claude-plugin/marketplace.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["metadata"] = {"version": "9.9.9"}
json.dump(d, open(p, "w"), indent=2)
PY
  echo '{"." : "1.0.0"}' > "$TEST_TMP/channel-bad/.release-please-manifest.json"
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/channel-bad" 2>&1 || true )
  [[ "$result" == *"!= release channel"* ]]
}

@test "check-marketplace: channel version match passes" {
  mk_fixture "$TEST_TMP/channel-ok"
  python3 - "$TEST_TMP/channel-ok/.claude-plugin/marketplace.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["metadata"] = {"version": "1.0.0"}
json.dump(d, open(p, "w"), indent=2)
PY
  echo '{"." : "1.0.0"}' > "$TEST_TMP/channel-ok/.release-please-manifest.json"
  bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/channel-ok"
}

@test "check-marketplace: plugin version pinned behind the channel fails" {
  mk_fixture "$TEST_TMP/plugin-pinned"
  python3 - "$TEST_TMP/plugin-pinned/.claude-plugin/marketplace.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["metadata"] = {"version": "1.1.0"}
d["plugins"][0]["version"] = "1.1.0"
json.dump(d, open(p, "w"), indent=2)
PY
  echo '{"." : "1.1.0"}' > "$TEST_TMP/plugin-pinned/.release-please-manifest.json"
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/plugin-pinned" 2>&1 || true )
  [[ "$result" == *"plugin sharekit version 1.0.0 != release channel 1.1.0"* ]]
}

@test "check-marketplace: plugin source with no component layout fails" {
  mk_fixture "$TEST_TMP/empty"
  python3 - "$TEST_TMP/empty/.claude-plugin/marketplace.json" <<'PY'
import json, sys
p = sys.argv[1]
data = json.load(open(p))
for pl in data["plugins"]:
    pl.pop("skills", None)
json.dump(data, open(p, "w"))
PY
  result=$( bash "$REPO_ROOT/scripts/check-marketplace.sh" "$TEST_TMP/empty" 2>&1 || true )
  [[ "$result" == *"installs empty"* ]]
}

@test "check-marketplace: sharekit.toml version drift fails" {
  mk_fixture "$TEST_TMP/profile-drift"
  local root="$TEST_TMP/profile-drift"
  jq '.metadata.version = "1.0.0"' "$root/.claude-plugin/marketplace.json" > "$root/marketplace.json"
  mv "$root/marketplace.json" "$root/.claude-plugin/marketplace.json"
  printf '{".":"1.0.0"}\n' > "$root/.release-please-manifest.json"
  printf '[profile]\nversion = "0.5.0"\n' > "$root/sharekit.toml"
  run bash "$REPO_ROOT/scripts/check-marketplace.sh" "$root"
  [ "$status" -ne 0 ]
  [[ "$output" == *"sharekit.toml profile.version 0.5.0 != release channel 1.0.0"* ]]
}

@test "check-marketplace: missing sharekit profile version fails" {
  mk_fixture "$TEST_TMP/profile-missing"
  local root="$TEST_TMP/profile-missing"
  jq '.metadata.version = "1.0.0"' "$root/.claude-plugin/marketplace.json" > "$root/marketplace.json"
  mv "$root/marketplace.json" "$root/.claude-plugin/marketplace.json"
  printf '{".":"1.0.0"}\n' > "$root/.release-please-manifest.json"
  printf '[profile]\nname = "fixture"\n[other]\nversion = "1.0.0"\n' > "$root/sharekit.toml"
  run bash "$REPO_ROOT/scripts/check-marketplace.sh" "$root"
  [ "$status" -ne 0 ]
  [[ "$output" == *"sharekit.toml profile.version"* ]]
}

@test "release-please includes the sharekit profile version" {
  jq -e 'any(.packages["."]["extra-files"][]; .type == "generic" and .path == "sharekit.toml")' "$REPO_ROOT/release-please-config.json"
  grep -Eq '^version = "[0-9]+[.][0-9]+[.][0-9]+" # x-release-please-version$' "$REPO_ROOT/sharekit.toml"
}
