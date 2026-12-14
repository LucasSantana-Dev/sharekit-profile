#!/usr/bin/env python3
"""Classify a note whose project copy and knowledge-brain copy share a name but differ.

Usage: collision.py <project-note> <brain-note>
Prints "<verdict>\t<reason>" on one line. Verdicts:
  brain_meta     the brain copy is the project copy plus what the brain's consolidation job
                 writes: `valid_to: YYYY-MM-DD` / `superseded_by: "[[note]]"` lines added inside
                 the frontmatter, or a whole frontmatter block on top of a note that had none.
                 The brain is newer.
  project_newer  both frontmatters carry modified:, the project's is later, and the brain has no
                 consolidation line the project lacks (copying would drop it).
  conflict       anything else, including unreadable files: a person decides.

Why: consolidation edits brain copies in place, so after every run push-protocol.sh saw a
same-named note with other content and blocked (29 notes of <project-a> on 2026-12-07).

Known limit: one snapshot cannot tell "the brain added valid_to" from "the project deleted it".
Both read as brain_meta and the brain's line wins; the reason names every line brought over.
Naive modified: values are read as local time. Stdlib only.
"""
import re
import sys
from datetime import datetime

# The exact shapes the consolidation job writes (all 122 such lines in the brain on 2026-12-07).
CONSOLIDATION_LINE = re.compile(r'^(valid_to: \d{4}-\d{2}-\d{2}|superseded_by: "\[\[[^\]\n]+\]\]")\s*$')
FRONTMATTER = re.compile(r"\A---\n.*?\n---\n", re.S)
MODIFIED = re.compile(r"""^\s*modified:\s*["']?([^"'\s]+)""", re.M)


def frontmatter(text):
    m = FRONTMATTER.match(text)
    return m.group(0) if m else ""


def brain_only_consolidation(project, brain):
    """Consolidation lines in the brain's frontmatter that the project does not have."""
    present = set(project.splitlines())
    return [line for line in frontmatter(brain).splitlines() if CONSOLIDATION_LINE.match(line) and line not in present]


def added_consolidation(project, brain):
    """The lines consolidation added, if dropping them from the brain gives the project; else None."""
    fm_lines = frontmatter(brain).count("\n")
    present = set(project.splitlines())
    kept, added = [], []
    for i, line in enumerate(brain.splitlines()):
        if i < fm_lines and CONSOLIDATION_LINE.match(line) and line not in present:
            added.append(line)
        else:
            kept.append(line)
    return added if added and kept == project.splitlines() else None


def only_added_frontmatter(project, brain):
    """Brain is a full frontmatter block on top of a project note that has none."""
    fm = frontmatter(brain)
    return bool(fm) and not frontmatter(project) and brain[len(fm):].strip() == project.strip()


def modified_at(text):
    m = MODIFIED.search(frontmatter(text))
    if not m:
        return None
    try:
        when = datetime.fromisoformat(m.group(1).replace("Z", "+00:00"))
    except ValueError:
        return None
    return when.astimezone()  # naive values are read as local time, so the two compare


def classify(project, brain):
    if project == brain:
        # Read with universal newlines: equal text here means the bytes differ only in line endings.
        return "conflict", "files differ only in line endings"
    added = added_consolidation(project, brain)
    if added:
        return "brain_meta", "brain adds " + ", ".join(added)
    if only_added_frontmatter(project, brain):
        return "brain_meta", "brain adds a frontmatter block"
    p, b = modified_at(project), modified_at(brain)
    if p and b and p > b:
        lost = brain_only_consolidation(project, brain)
        if lost:
            return "conflict", "project modified is later but copying would drop " + ", ".join(lost)
        return "project_newer", f"project modified {p.isoformat()} is later than brain {b.isoformat()}"
    if p and b:
        return "conflict", f"brain modified {b.isoformat()} is not older than project {p.isoformat()}"
    return "conflict", "content differs and modified: is missing on one side"


def main(argv):
    if len(argv) != 3:
        print("usage: collision.py <project-note> <brain-note>", file=sys.stderr)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as fp:
            project = fp.read()
        with open(argv[2], encoding="utf-8") as fp:
            brain = fp.read()
    except (OSError, UnicodeDecodeError) as exc:
        print(f"conflict\tunreadable: {exc}")
        return 0
    verdict, reason = classify(project, brain)
    print(f"{verdict}\t{reason}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
