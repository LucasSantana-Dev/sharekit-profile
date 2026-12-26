#!/usr/bin/env python3
"""Run the same inputs on two versions of a repo and show what changed.

This is not a sandbox. The code under test runs with your own permissions and network.
Only run code you would run anyway.

usage: compare.py [options] -- CMD [ARG...]
{root} (the version's copy) and {dir} (the case's folder) are replaced in CMD, and in each case's
args, stdin, env values and files contents. Not in file names, not in expect.
Exit 0: every case is same or fixed and there is no warning. Exit 1: a case is anything else,
or there is a warning. Exit 2: not compared.
"""

import argparse
import contextlib
import difflib
import hashlib
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import threading
import unicodedata
from concurrent.futures import ThreadPoolExecutor

LABELS = ("same", "changed", "fixed", "broken", "failing", "not-run", "unstable")
CAP, READ_LIMIT = 1 << 20, 8 << 20
LIVE, LOCK, STOP = set(), threading.Lock(), threading.Event()


class NotCompared(Exception):
    pass


def git(repo, *args, **extra):
    env = {k: v for k, v in os.environ.items()
           if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR")}
    env.update(GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1", **extra)
    quiet = ["-c", "core.hooksPath=/dev/null", "-c", "core.splitIndex=false", "-c", "core.sparseCheckout=false"]
    done = subprocess.run(["git", "-C", repo, *quiet, *args], env=env, capture_output=True)
    if done.returncode:
        raise NotCompared(f"git {args[0]} failed: {done.stderr.decode('utf-8', 'replace').strip()}")
    return done.stdout


def checkout(repo, ref, dest):
    try:
        commit = git(repo, "rev-parse", "--verify", "--quiet", "--end-of-options", ref + "^{commit}")
    except NotCompared:
        raise NotCompared(f"ref does not resolve: {ref}") from None
    index = {"GIT_INDEX_FILE": dest + ".index"}
    os.mkdir(dest)
    git(repo, "read-tree", commit.decode().strip(), **index)
    git(repo, "checkout-index", "-a", f"--prefix={dest}/", **index)


def copy_worktree(repo, dest):
    os.mkdir(dest)
    listed = git(repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard")
    for name in {os.fsdecode(n) for n in listed.split(b"\0") if n}:
        parts = name.rstrip("/").split("/")
        # A parent turned into a symlink means the file is gone; following it could write outside the copy.
        if any(os.path.islink(os.path.join(repo, *parts[:i])) for i in range(1, len(parts))):
            continue
        source, target = os.path.join(repo, *parts), os.path.join(dest, *parts)
        if not os.path.lexists(source):
            continue
        if os.path.isdir(source) and not os.path.islink(source):  # submodule or nested repo
            os.makedirs(target, exist_ok=True)
            continue
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(source, target, follow_symlinks=False)


def walk(folder, unlock=False):
    """Yield (name, path, lstat) for folder ("./") and all under it; a real directory's name ends in "/".

    With unlock, the owner gets access to what a run made unreadable, after its mode was read."""
    def look(path):
        info = os.lstat(path)
        folder_like = stat.S_ISDIR(info.st_mode)
        need = 0o700 if folder_like else 0o400
        # A hard link may be a file outside the run folders, so its mode is not ours to change.
        mine = folder_like or info.st_nlink == 1
        if unlock and mine and not stat.S_ISLNK(info.st_mode) and info.st_mode & need != need:
            os.chmod(path, stat.S_IMODE(info.st_mode) | need)
        name = os.path.relpath(path, folder)
        return name + "/" if folder_like else name, path, info

    if not os.path.lexists(folder):
        return
    top = look(folder)
    yield top
    if stat.S_ISDIR(top[2].st_mode):
        for parent, dirs, names in os.walk(folder):
            for name in dirs + names:
                yield look(os.path.join(parent, name))


def entries(folder):
    """Everything under folder that is not a real directory."""
    return (found for found in walk(folder) if not stat.S_ISDIR(found[2].st_mode))


def manifest(root):
    """What a version holds, to tell two identical copies apart from two different ones."""
    held = {}
    for name, path, info in entries(root):
        if stat.S_ISLNK(info.st_mode):
            held[name] = ("link", os.readlink(path))
        else:
            with open(path, "rb") as handle:
                held[name] = (bool(info.st_mode & 0o100), handle.read())
    return held


def listing(root):
    # A directory's size and mtime move with any write inside it, so only its mode counts.
    return {name: (info.st_mode,) if stat.S_ISDIR(info.st_mode) else (info.st_mode, info.st_size, info.st_mtime_ns)
            for name, _, info in walk(root)}


def capture(path, norm):
    """Return (normalised text, was it cut). A cut text ends in a checksum of what was left out."""
    with open(path, "rb") as handle:
        text = norm(handle.read(READ_LIMIT).decode("utf-8", "surrogateescape"))
        if len(text) <= CAP and os.fstat(handle.fileno()).st_size <= READ_LIMIT:
            return text, False
        digest = hashlib.sha256(text.encode("utf-8", "surrogateescape"))
        for rest in iter(lambda: handle.read(CAP), b""):
            digest.update(rest)
    return f"{text[:CAP]}\n[cut at 1 MB; sha256 {digest.hexdigest()[:16]}]\n", True


def snapshot(folder, norm):
    """Map each file and directory under folder, and folder itself, to a text form of its mode and content."""
    seen = {}
    for name, path, info in walk(folder, unlock=True):
        mode = f"(mode {stat.S_IMODE(info.st_mode):o})\n"
        if stat.S_ISLNK(info.st_mode):
            seen[name] = "-> " + norm(os.readlink(path))
        elif stat.S_ISDIR(info.st_mode):
            seen[name] = mode
        elif not stat.S_ISREG(info.st_mode):
            seen[name] = mode + "(special file)"
        else:
            try:
                seen[name] = mode + capture(path, norm)[0]
            except PermissionError:
                seen[name] = mode + "(unreadable)"
    return seen


def spellings(path):
    """Every way the system may write this path."""
    found = {path, os.path.realpath(path)}
    if sys.platform == "darwin":
        found |= {p[8:] if p.startswith("/private/") else "/private" + p for p in found}
    return found


def drop_bytecode(found):
    """Forget .pyc files under HOME, where macOS system Python caches them, and directories holding only those."""
    caches = [name for name in found if name.startswith("<home>/") and name.endswith(".pyc")]
    above = {name[:i + 1] for name in caches for i, char in enumerate(name) if char == "/"}
    for name in caches:
        del found[name]
    rest = [name for name in found if name not in above]
    for folder in above:
        if not any(name.startswith(folder) for name in rest):
            found.pop(folder, None)


def normaliser(paths):
    """Return a function that replaces each real path, in every spelling, by its tag."""
    table = {}
    for path, tag in paths:
        table.update(dict.fromkeys(spellings(path), tag))
    pattern = re.compile("|".join(map(re.escape, sorted(table, key=len, reverse=True))))
    return lambda text: pattern.sub(lambda m: table[m.group()], text)


def kill_group(pid):
    with contextlib.suppress(OSError):
        os.killpg(pid, signal.SIGKILL)


def execute(argv, timeout, **options):
    """Run argv in its own process group and leave no process of that group behind."""
    with LOCK:
        if STOP.is_set():
            raise NotCompared("interrupted")
        try:
            proc = subprocess.Popen(argv, start_new_session=True, **options)
        except OSError as error:
            raise NotCompared(f"the command cannot start: {error.strerror}: {argv[0]}") from None
        LIVE.add(proc.pid)
    try:
        code = proc.wait(timeout)
    except subprocess.TimeoutExpired:
        code = "timeout"
    finally:
        kill_group(proc.pid)
        proc.wait()
        LIVE.discard(proc.pid)
    return f"signal {-code}" if code != "timeout" and code < 0 else code


def run(args, case, root, base):
    """Run one case once on one version and return its outcome."""
    own = tempfile.mkdtemp(dir=base)
    folder, home, tmp = (os.path.join(own, n) for n in ("dir", "home", "tmp"))
    for path in (folder, home, tmp):
        os.mkdir(path)

    def fill(value):
        return value.replace("{root}", root).replace("{dir}", folder)

    for name, content in case.get("files", {}).items():
        os.makedirs(os.path.dirname(os.path.join(folder, name)), exist_ok=True)
        with open(os.path.join(folder, name), "w", encoding="utf-8", newline="") as handle:
            handle.write(fill(content))
    norm = normaliser([(root, "<root>"), (folder, "<dir>"), (home, "<home>"), (tmp, "<tmp>")])
    watched = (("", folder), ("<home>/", home), ("<tmp>/", tmp))

    def written():
        found = {prefix + name: value for prefix, place in watched for name, value in snapshot(place, norm).items()}
        drop_bytecode(found)
        return found

    before = written()
    argv = [fill(a) for a in args.cmd + case.get("args", [])]
    variables = {"PATH": os.environ.get("PATH", os.defpath), "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8",
                 "HOME": home, "TMPDIR": tmp}
    variables.update({k: os.environ[k] for k in args.keep_env if k in os.environ})
    variables.update({k: fill(v) for k, v in case.get("env", {}).items()})
    stdin, stdout, stderr = (os.path.join(own, n) for n in ("stdin", "stdout", "stderr"))
    with open(stdin, "wb") as handle:
        handle.write(fill(case.get("stdin", "")).encode("utf-8", "surrogateescape"))
    with open(stdin, "rb") as source, open(stdout, "wb") as sink, open(stderr, "wb") as errors:
        code = execute(argv, args.timeout, cwd=root, env=variables, stdin=source, stdout=sink, stderr=errors)
    after = written()
    files = {}
    for name in sorted({*before, *after}):
        if before.get(name) != after.get(name):
            state = "created" if name not in before else "deleted" if name not in after else "changed"
            files[name] = f"{name} ({state})\n{after.get(name, before.get(name))}"
    (out, out_cut), (err, err_cut) = capture(stdout, norm), capture(stderr, norm)
    return {"exit": code, "stdout": out, "stderr": err, "files": files, "cut": out_cut or err_cut}


def never_ran(code):
    """Timed out, ended by a signal, or the command could not be run."""
    return isinstance(code, str) or code in (126, 127)


def meets(expect, outcome):
    """True only when the run shows that the expectation holds."""
    code, streams = outcome["exit"], (outcome["stdout"], outcome["stderr"])
    # A run that never finished, or a command that never ran, confirms nothing.
    if never_ran(code) and expect.get("exit") != code:
        return False
    if "exit" in expect and code != expect["exit"]:
        return False
    if "output" in expect and not any(re.search(expect["output"], s) for s in streams):
        return False
    if "not_output" not in expect:
        return True
    return not outcome["cut"] and not any(re.search(expect["not_output"], s) for s in streams)


def proven(case, outcome):
    """The run met an expect that names what the code must do, not only what it must not."""
    expect = case.get("expect", {})
    return ("exit" in expect or "output" in expect) and meets(expect, outcome)


def judge(case, old, new):
    """Label one case from its two old and two new outcomes."""
    if all(never_ran(o["exit"]) and not meets(case.get("expect", {}), o) for o in old + new):
        return "not-run"
    unstable = old[0] != old[1] or new[0] != new[1]
    if "expect" in case:
        old_met = any(meets(case["expect"], o) for o in old)
        new_met = [meets(case["expect"], o) for o in new]
        if not any(new_met):
            return "broken" if old_met else "failing"
        if not unstable and not old_met:
            return "fixed"
    if unstable:
        return "unstable"
    return "changed" if old[0] != new[0] else "same"


def warn(results, roots, before):
    """Reasons to doubt a comparison that did run."""
    found = []
    for case, _, old, new in results:
        if any(o["cut"] for o in old + new):
            found.append(f"{case['name']}: output was cut at 1 MB per stream; only a checksum covers the rest")
    outcomes = [o for _, _, old, new in results for o in old + new]
    # A missing script can exit like a refusal, so a failing exit code alone does not show the code ran.
    evidence = any(proven(case, o) and (o["exit"] == 0 or "output" in case["expect"])
                   for case, _, old, new in results for o in old + new)
    if len(results) > 1 and not evidence and all(o == outcomes[0] for o in outcomes):
        found.append(f"all {len(results)} cases gave the same outcome on both versions; "
                     "the inputs probably do not reach the code "
                     '(add a case that must pass, or an "output" to "expect")')
    for side, root in roots.items():
        after = listing(root)
        touched = sorted(n for n in {*before[side], *after} if before[side].get(n) != after.get(n)
                         and "__pycache__" not in n.split(os.sep)[:-1])
        if touched:
            found.append(f"the runs changed files in the {side} copy, later cases saw them: "
                         + ", ".join(touched[:5]))
    return found


def own_repo(args, repo):
    """A pattern finding a path into the user's repo, which would run the user's own files on both sides."""
    cdup = os.fsdecode(git(args.repo, "rev-parse", "--show-cdup")[:-1])
    given = os.path.normpath(os.path.join(os.path.abspath(args.repo), cdup))
    own = "|".join(map(re.escape, spellings(given) | spellings(repo)))
    # Whole components only: the path starts a word (or follows a short option) and ends at "/" or a delimiter.
    return re.compile(rf"""(?:^-\w|^|(?<=[\s=:;,'"(<>|&@]))(?:{own})(?![^/\s:;,'"=()<>|&])""")


def carry(repo, roots, copies, into):
    """Copy paths that git does not carry into both versions, symlinks inside them kept as symlinks."""
    for item in copies:
        path = os.path.normpath(item)
        if os.path.isabs(path) or path.split(os.sep)[0] in (".", "..", ".git"):
            raise NotCompared(f"--copy must be a relative path inside the repo: {item}")
        source = os.path.join(repo, path)
        if not os.path.exists(source):
            raise NotCompared(f"--copy path does not exist: {item}")
        for root in roots.values():
            target = os.path.join(root, path)
            parent = os.path.realpath(os.path.dirname(target))
            if os.path.lexists(target) or os.path.commonpath([parent, os.path.realpath(root)]) != os.path.realpath(root):
                raise NotCompared(f"--copy path is already in the copy, or leads out of it: {item}")
            os.makedirs(parent, exist_ok=True)
            if os.path.isdir(source):
                shutil.copytree(source, target, symlinks=True)
            else:
                shutil.copy2(source, target)
            for name, found, info in entries(target):
                if stat.S_ISLNK(info.st_mode) and os.path.isabs(os.readlink(found)) and into.match(os.readlink(found)):
                    raise NotCompared(f"--copy: the link {os.path.join(path, name)} points into your own repo, "
                                      "so a run could reach your files")


def diff(old, new):
    lines = list(difflib.unified_diff(old.split("\n"), new.split("\n"), lineterm="", n=2))[2:]
    if len(lines) > 20:
        lines[20:] = [f"... {len(lines) - 20} more lines cut"]
    return lines


def describe(first, second, one, two):
    """Lines saying how two outcomes differ."""
    codes = (o["exit"] if isinstance(o["exit"], str) else f"exit {o['exit']}" for o in (first, second))
    lines = [f"  {side}: {code}" for side, code in zip((one, two), codes)]
    for part in ("stdout", "stderr", "files"):
        texts = [o[part] if part != "files" else "\n".join(o[part].values()) for o in (first, second)]
        if texts[0] != texts[1]:
            lines.append(f"  {part}:")
            lines += [f"    {line}" for line in diff(*texts)]
    return lines


def visible(line):
    """Escape control and format characters, so program output cannot drive the terminal."""
    return "".join(c if c == "\t" or unicodedata.category(c)[0] != "C"
                   else f"\\x{ord(c):02x}" if ord(c) < 256 else f"\\u{ord(c):04x}" for c in line)


def report(results, warnings, as_json):
    counts = {label: sum(r[1] == label for r in results) for label in LABELS}
    differing = [r for r in results if r[1] != "same"]
    if as_json:
        cases = [{"name": case["name"], "label": label, "args": case.get("args", []),
                  "stdin": case.get("stdin", ""), "old": old, "new": new} for case, label, old, new in differing]
        print(json.dumps({"status": "compared", "cases": cases, "summary": counts,
                          "total": len(results), "warnings": warnings}))
        return
    lines = []
    for case, label, old, new in differing:
        lines += [f"{label}: {case['name']}",
                  f"  args: {json.dumps(case.get('args', []), ensure_ascii=False)}",
                  f"  stdin: {json.dumps(case.get('stdin', '')[:200], ensure_ascii=False)}"]
        wavering = [(side, runs) for side, runs in (("old", old), ("new", new)) if runs[0] != runs[1]]
        if label == "unstable":
            for side, runs in wavering:
                lines += describe(*runs, f"{side} run 1", f"{side} run 2")
        else:
            lines += describe(old[0], new[0], "old", "new")
    lines += [f"WARNING: {warning}" for warning in warnings]
    totals = ", ".join(f"{n} {label}" for label, n in counts.items())
    lines.append(f"{len(results)} cases: {totals}, {len(warnings)} warnings")
    for line in lines:
        print(visible(line))


def text(value):
    """A string the operating system will accept."""
    if not isinstance(value, str) or "\0" in value:
        return False
    try:
        value.encode("utf-8")
    except UnicodeError:
        return False
    return True


def text_map(value):
    return isinstance(value, dict) and all(text(k) and text(v) for k, v in value.items())


def unique(pairs):
    found = dict(pairs)
    if len(found) != len(pairs):
        raise ValueError("repeated key")
    return found


def check_case(case):
    """Return what is wrong with one case, or None."""
    if not isinstance(case, dict):
        return "not an object"
    unknown = sorted(set(case) - {"name", "args", "stdin", "files", "env", "expect"})
    if unknown:
        return f"unknown key: {unknown[0]}"
    if not text(case.get("name")) or not case["name"]:
        return "missing name"
    args = case.get("args", [])
    if not isinstance(args, list) or not all(map(text, args)):
        return "args must be a list of strings"
    if not text(case.get("stdin", "")):
        return "stdin must be a string"
    variables = case.get("env", {})
    if not text_map(variables) or any(not k or "=" in k for k in variables):
        return "env must map names to strings"
    files = case.get("files", {})
    if not text_map(files):
        return "files must map paths to strings"
    paths = [os.path.normpath(name) for name in files]
    for name, path in zip(files, paths):
        if not name or name.endswith("/") or os.path.isabs(path) or path.split(os.sep)[0] in (".", ".."):
            return f"files path must stay inside {{dir}}: {name!r}"
        if any(other.startswith(path + os.sep) for other in paths) or paths.count(path) > 1:
            return f"files paths collide: {name!r}"
    expect = case.get("expect", {})
    if not isinstance(expect, dict) or set(expect) - {"exit", "output", "not_output"}:
        return "expect takes only exit, output, not_output"
    if "exit" in expect and type(expect["exit"]) is not int:
        return "expect.exit must be an integer"
    for key in ("output", "not_output"):
        if key in expect:
            if not text(expect[key]):
                return f"expect.{key} must be a string"
            try:
                re.compile(expect[key])
            except re.error as error:
                return f"bad regex in expect.{key}: {error}"
    return None


def load_cases(path):
    cases, names = [], set()
    try:
        with open(path, encoding="utf-8") as handle:
            lines = handle.read().split("\n")
    except (OSError, UnicodeError) as error:
        raise NotCompared(f"case file cannot be read: {error}") from None
    for number, line in enumerate(lines, 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        try:
            case = json.loads(line, object_pairs_hook=unique)
            wrong = check_case(case)
        except (ValueError, RecursionError) as error:
            wrong = f"invalid JSON: {error}"
        if not wrong and case["name"] in names:
            wrong = "repeated name"
        if wrong:
            raise NotCompared(f"case file line {number}: {wrong}")
        names.add(case["name"])
        cases.append(case)
    if not cases:
        raise NotCompared("case file has no cases")
    return cases


def parse(argv):
    split = argv.index("--") if "--" in argv else len(argv)
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--old", required=True, metavar="REF")
    parser.add_argument("--new", metavar="REF", help="default: the working tree")
    parser.add_argument("--cases", required=True, metavar="FILE", help="JSON Lines")
    parser.add_argument("--repo", default=".", metavar="DIR")
    parser.add_argument("--copy", action="append", default=[], metavar="PATH", help="copied into both versions")
    parser.add_argument("--keep-env", action="append", default=[], metavar="NAME")
    parser.add_argument("--timeout", type=float, default=20, metavar="SECONDS")
    parser.add_argument("--jobs", type=int, default=4, metavar="N")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv[:split])
    args.cmd = argv[split + 1:]
    if not args.cmd:
        parser.error("give the command after --")
    if args.jobs < 1 or not 0 < args.timeout < 1e9:
        parser.error("--jobs and --timeout must be positive")
    return args


def compare(args, base):
    cases = load_cases(args.cases)
    repo = os.fsdecode(git(args.repo, "rev-parse", "--show-toplevel")[:-1])
    into = own_repo(args, repo)
    given = args.cmd + [os.environ.get(name, "") for name in args.keep_env]
    for case in cases:
        given += case.get("args", []) + list(case.get("env", {}).values())
    for value in given:
        if into.search(value) or (os.path.isabs(value) and into.match(os.path.realpath(value))):
            raise NotCompared(f"a path into your own repo would run your files on both sides, use {{root}}: {value}")
    roots = {side: os.path.join(base, side) for side in ("old", "new")}
    checkout(repo, args.old, roots["old"])
    if args.new is None:
        copy_worktree(repo, roots["new"])
    else:
        checkout(repo, args.new, roots["new"])
    if manifest(roots["old"]) == manifest(roots["new"]):
        raise NotCompared("both versions have identical content")
    carry(repo, roots, args.copy, into)
    before = {side: listing(root) for side, root in roots.items()}
    pool = ThreadPoolExecutor(args.jobs)
    try:
        pending = [{side: [pool.submit(run, args, case, roots[side], base) for _ in range(2)] for side in roots}
                   for case in cases]
        results = []
        for case, futures in zip(cases, pending):
            old, new = ([future.result() for future in futures[side]] for side in roots)
            results.append((case, judge(case, old, new), old, new))
    finally:
        with LOCK:
            STOP.set()
            for pid in list(LIVE):
                kill_group(pid)
        pool.shutdown(cancel_futures=True)
    for index, side in ((2, "old"), (3, "new")):
        if all(o["exit"] in ("timeout", 126, 127) for r in results for o in r[index]):
            raise NotCompared(f"every run of the {side} version timed out or ended in 126 or 127")
    ran = any(o["exit"] == 0 or proven(case, o) for case, _, old, new in results for o in old + new)
    if not ran:
        raise NotCompared("nothing shows that the code ran: no run exited 0; "
                          'if that exit is intended, add expect {"exit": N} to the case')
    return results, warn(results, roots, before)


def remove(folder):
    """Delete the temp dir even if a run took permissions away inside it."""
    for parent, dirs, _ in os.walk(folder):
        for name in dirs:
            path = os.path.join(parent, name)
            if not os.path.islink(path):
                with contextlib.suppress(OSError):
                    os.chmod(path, 0o700)
    shutil.rmtree(folder, ignore_errors=True)


def interrupt(number, _frame):
    for again in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(again, signal.SIG_IGN)  # a second signal must not cut the cleanup short
    raise KeyboardInterrupt


def not_compared(reason, as_json):
    """Keep valid CLI invocations machine-readable even when comparison cannot run."""
    if as_json:
        print(json.dumps({"status": "not-compared", "reason": str(reason)}))
    else:
        print(visible(f"NOT COMPARED: {reason}"))
    return 2


def main(argv):
    args = parse(argv)
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, interrupt)
    base = None
    try:
        base = tempfile.mkdtemp(prefix="compare-")
        results, warnings = compare(args, base)
    except KeyboardInterrupt:
        return not_compared("interrupted", args.json)
    except NotCompared as reason:
        return not_compared(reason, args.json)
    except Exception as error:  # a crash must not exit 1, which means "compared, and it differs"
        return not_compared(f"{type(error).__name__}: {error}", args.json)
    finally:
        if base:
            remove(base)
    report(results, warnings, args.json)
    return int(bool(warnings) or any(r[1] not in ("same", "fixed") for r in results))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
