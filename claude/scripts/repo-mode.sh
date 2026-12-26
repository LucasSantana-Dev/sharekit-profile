#!/usr/bin/env bash
# repo-mode.sh - print "solo" or "cooperative" for the repo containing $1 (default: cwd).
# Optional second arg --strict: print verified:solo or verified:cooperative,
# or exit 1 on unknown/error; only for new opt-in personal-context injection.
#
# Cooperative repos are team/employer/third-party repos where the harness must act as
# a guest: no personal-vault recall injection, no memory writes into personal stores,
# no convention imposition, tightened autonomy. See standards/cooperative-mode.md.
#
# Resolution order:
#   0. Optional machine-local override, ~/.claude/repo-mode.local.sh (path set by
#      REPO_MODE_LOCAL), run with $DIR as $1. Its answer counts only when it exits 0
#      within 3s and prints exactly "solo" or "cooperative"; else continue below.
#   1. Explicit marker: <repo-root>/.agents/mode containing "cooperative" or "solo"
#      (gitignore it in team repos; it is a personal posture flag, not team config).
#   2. Remote-owner heuristic: owner in the personal allowlist => solo.
#   3. No remote => solo (local experiments are operator-owned by definition).
#   4. Anything else => cooperative (secure default for unknown orgs).
set -u

DIR="${1:-$PWD}"
strict=false
[ "${2:-}" = "--strict" ] && strict=true

# The optional strict protocol is for context injection. A distinct response
# prevents an older installed classifier (which ignores --strict) from being
# mistaken for verified posture. Unknown/error exits nonzero with no answer.
answer() {
  if $strict; then printf 'verified:%s\n' "$1"; else printf '%s\n' "$1"; fi
  exit 0
}
if $strict; then
  # Git location overrides may select a different repository than the event
  # directory. Strict posture is about the repository actually on disk there.
  [ -z "${GIT_DIR:-}${GIT_WORK_TREE:-}${GIT_COMMON_DIR:-}${GIT_INDEX_FILE:-}" ] || exit 1
  DIR=$(cd "$DIR" 2>/dev/null && pwd -P) || exit 1
  TOP=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || exit 1
  [ -n "$TOP" ] || exit 1
  TOP=$(cd "$TOP" 2>/dev/null && pwd -P) || exit 1
  case "$DIR/" in "$TOP/"*) ;; *) exit 1 ;; esac
  REMOTES=$(git -C "$TOP" remote 2>/dev/null) || exit 1
  URL=""
  if [ -n "$REMOTES" ]; then
    URL=$(git -C "$TOP" remote get-url origin 2>/dev/null) || exit 1
    [ -n "$URL" ] || exit 1
  fi
fi
# Runs on every prompt, so the local file is bounded. perl, not timeout(1): stock
# macOS has none. perl reads the answer itself, so a process that leaves the
# group cannot hold this script past the alarm, and it checks the raw bytes,
# which $() would trim.
LOCAL="${REPO_MODE_LOCAL:-${HOME:+$HOME/.claude/repo-mode.local.sh}}"
if [ -f "$LOCAL" ]; then
  if M=$(perl -e '
    pipe(my $r, my $w) or exit 1;
    my $p = fork // exit 1;
    if (!$p) { setpgrp; open(STDOUT, ">&", $w) or exit 127; exec @ARGV; exit 127 }
    close $w;
    $SIG{ALRM} = sub { kill "KILL", -$p; exit 124 };
    alarm 3;
    waitpid $p, 0; my $rc = $?;
    kill "KILL", -$p;  # stragglers in the group would hold the pipe open
    my ($in, $out) = ("", "");  # only what is already there: no waiting for EOF
    vec($in, fileno($r), 1) = 1;
    sysread($r, $out, 64) if select($in, undef, undef, 0);
    exit 1 if $rc || ($out // "") !~ /\A(solo|cooperative)\n?\z/;
    print $1
  ' bash "$LOCAL" "$DIR" </dev/null 2>/dev/null); then
    # Strict mode keeps a cooperative override as a veto; an override that
    # says solo still needs an independently verified local marker or origin.
    if ! $strict || [ "$M" = "cooperative" ]; then answer "$M"; fi
  elif $strict; then
    exit 1
  fi
fi

if ! $strict; then
  TOP=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || answer solo
fi

MARKER="$TOP/.agents/mode"
if [ -f "$MARKER" ]; then
  if $strict; then
    M=$(head -1 "$MARKER" 2>/dev/null) || exit 1
    M=$(printf '%s' "$M" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]') || exit 1
    case "$M" in
      cooperative) answer cooperative ;;
      solo)
        # A tracked or symlinked solo marker is repo content, not a verified
        # operator-local posture declaration. It must not enable injection.
        TRACKED=$(git -C "$TOP" ls-files -- .agents/mode 2>/dev/null) || exit 1
        [ -z "$TRACKED" ] && [ ! -L "$MARKER" ] && [ ! -L "$TOP/.agents" ] || exit 1
        answer solo ;;
      *) exit 1 ;;
    esac
  else
    M=$(head -1 "$MARKER" 2>/dev/null | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
    case "$M" in solo|cooperative) answer "$M";; esac
  fi
elif $strict && { [ -e "$MARKER" ] || [ -L "$MARKER" ]; }; then
  exit 1
fi
# No remote alone is not proof of solo mode. Only the local marker above may
# establish that posture for a strict no-remote repository.
if $strict && [ -z "$URL" ]; then exit 1; fi

# Committer diversity (multi-person-work-ethics 2.4: team behavior is the standing
# default, and it outranks org ownership): >=2 non-operator, non-bot committers in
# the last 180 days means other people work here, whatever the remote says.
# Explicit HEAD + </dev/null: with no revision, git shortlog reads a log from stdin
# when stdin is not a tty and blocks forever on an open pipe. No commits => 0.
OTHERS=0
if $strict; then
  git -C "$TOP" rev-parse -q --verify HEAD >/dev/null 2>&1 || exit 1
  HISTORY=$(git -C "$TOP" shortlog -sne --since="180 days ago" HEAD </dev/null 2>/dev/null) || exit 1
  OTHERS=$(printf '%s\n' "$HISTORY" | awk 'NF && tolower($0) !~ /lucas|bot|dependabot|renovate|github-actions|coderabbit|greptile/ { n++ } END { print n+0 }') || exit 1
else
  git -C "$TOP" rev-parse -q --verify HEAD >/dev/null 2>&1 && \
  OTHERS=$(git -C "$TOP" shortlog -sne --since="180 days ago" HEAD </dev/null 2>/dev/null \
    | grep -viE "lucas|bot|dependabot|renovate|github-actions|coderabbit|greptile" \
    | wc -l | tr -d ' ')
fi
[ "${OTHERS:-0}" -ge 2 ] && answer cooperative

if $strict; then
  # The allowlist is meaningful only for a verified GitHub origin with a
  # recognizable owner/repo path; all other hosts/configurations stay guest.
  ORIGIN_RE='^(git@github\.com:|https://github\.com/)([A-Za-z0-9-]+)/[^[:space:]/]+/?$'
  [[ "$URL" =~ $ORIGIN_RE ]] || answer cooperative
  OWNER="${BASH_REMATCH[2]}"
else
  URL=$(git -C "$TOP" remote get-url origin 2>/dev/null || true)
  [ -z "$URL" ] && answer solo
  OWNER=$(printf '%s' "$URL" | sed -E 's#(git@github.com:|https://github.com/)([^/]+)/.*#\2#')
fi
# Personal orgs/accounts that count as solo (space-separated; override via env).
# Quoted-string form keeps public-profile sanitization placeholders valid shell.
SOLO_OWNERS="${SOLO_OWNERS:-<github-user> <project-b>-Projects}"
case " $SOLO_OWNERS " in
  *" $OWNER "*) answer solo ;;
  *) answer cooperative ;;
esac
