"""Tests for references/collision.py and the collision step of references/push-protocol.sh.

Run: python3 -m unittest discover -s knowledge-loop/tests
Stdlib only. The end-to-end cases build a throwaway knowledge-brain repo with a bare remote,
so nothing outside a temp dir is touched.
"""
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

REFS = pathlib.Path(__file__).resolve().parent.parent / "references"
sys.path.insert(0, str(REFS))
import collision  # noqa: E402

NOTE = """---
name: demo-note
description: "a demo"
metadata:
  type: project
  modified: 2026-12-01T10:00:00.000Z
---

Body line one.
Body line two.
"""

NO_FM = "# Sub-index\n\nOne pointer per line.\n"
STAMP = "  modified: 2026-12-01T10:00:00.000Z\n"


def add_fm_lines(text, *lines):
    return text.replace(STAMP, STAMP + "".join(line + "\n" for line in lines))


def with_consolidation(text):
    return add_fm_lines(text, "valid_to: 2026-12-07", 'superseded_by: "[[other-note]]"')


def with_frontmatter(text):
    return '---\nname: sub-index\ndescription: "Sub-index"\nmetadata:\n  type: reference\n---\n\n' + text


def edited(text, day="06"):
    """Same note, body edited and modified: bumped to 2026-12-<day>."""
    return text.replace("2026-12-01T10", f"2026-12-{day}T10").replace("line two", "line 2")


class Classify(unittest.TestCase):
    def verdict(self, project, brain):
        return collision.classify(project, brain)[0]

    def test_consolidation_lines_added_is_brain_meta(self):
        verdict, reason = collision.classify(NOTE, with_consolidation(NOTE))
        self.assertEqual(verdict, "brain_meta")
        self.assertIn("valid_to: 2026-12-07", reason)  # the log names what came over

    def test_frontmatter_prepended_is_brain_meta(self):
        self.assertEqual(self.verdict(NO_FM, with_frontmatter(NO_FM)), "brain_meta")

    def test_line_already_in_project_is_kept_not_dropped(self):
        project = add_fm_lines(NOTE, "valid_to: 2026-12-07")
        brain = add_fm_lines(NOTE, "valid_to: 2026-12-07", 'superseded_by: "[[other-note]]"')
        self.assertEqual(self.verdict(project, brain), "brain_meta")

    def test_changed_valid_to_is_conflict(self):
        project = add_fm_lines(NOTE, "valid_to: 2026-12-01")
        self.assertEqual(self.verdict(project, add_fm_lines(NOTE, "valid_to: 2026-12-07")), "conflict")

    def test_duplicated_valid_to_is_conflict(self):
        project = add_fm_lines(NOTE, "valid_to: 2026-12-07")
        brain = add_fm_lines(NOTE, "valid_to: 2026-12-07", "valid_to: 2026-12-07")
        self.assertEqual(self.verdict(project, brain), "conflict")

    def test_other_shape_of_consolidation_key_is_conflict(self):
        self.assertEqual(self.verdict(NOTE, add_fm_lines(NOTE, "valid_to: soon")), "conflict")

    def test_consolidation_key_in_body_is_conflict(self):
        self.assertEqual(self.verdict(NOTE, NOTE + "valid_to: 2026-12-07\n"), "conflict")

    def test_consolidation_plus_body_edit_is_conflict(self):
        brain = with_consolidation(NOTE).replace("line two", "line 2")
        self.assertEqual(self.verdict(NOTE, brain), "conflict")

    def test_frontmatter_on_top_of_edited_body_is_conflict(self):
        self.assertEqual(self.verdict(NO_FM, with_frontmatter(NO_FM + "more\n")), "conflict")

    def test_line_endings_only_is_conflict_not_brain_meta(self):
        self.assertEqual(self.verdict(NOTE.replace("\n", "\r\n"), NOTE), "conflict")
        self.assertEqual(collision.classify(NOTE, NOTE)[1], "files differ only in line endings")

    def test_project_modified_later_is_project_newer(self):
        self.assertEqual(self.verdict(edited(NOTE), NOTE), "project_newer")

    def test_project_newer_that_would_drop_consolidation_is_conflict(self):
        verdict, reason = collision.classify(edited(NOTE), with_consolidation(NOTE))
        self.assertEqual(verdict, "conflict")
        self.assertIn("would drop", reason)

    def test_brain_modified_later_is_conflict(self):
        self.assertEqual(self.verdict(NOTE, edited(NOTE)), "conflict")

    def test_same_modified_with_other_text_is_conflict(self):
        self.assertEqual(self.verdict(NOTE, NOTE.replace("line two", "line 2")), "conflict")

    def test_no_modified_with_other_text_is_conflict(self):
        self.assertEqual(self.verdict(NO_FM, NO_FM + "extra\n"), "conflict")

    def test_naive_and_aware_modified_compare(self):
        project = NOTE.replace("2026-12-01T10:00:00.000Z", "2026-12-09T10:00:00").replace("two", "2")
        self.assertEqual(self.verdict(project, NOTE), "project_newer")


class PushProtocol(unittest.TestCase):
    """push-protocol.sh against planted copies in a throwaway brain with a bare remote."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.tmp.name)
        self.brain = self.root / "dev" / "knowledge-brain"
        self.mem = self.brain / "memory"
        self.proj = self.root / "project-memory"
        self.mem.mkdir(parents=True)
        self.proj.mkdir()
        self.env = {
            **os.environ,
            "DEV_ROOT": str(self.root / "dev"),
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "t",
            "GIT_AUTHOR_EMAIL": "t@example.invalid",
            "GIT_COMMITTER_NAME": "t",
            "GIT_COMMITTER_EMAIL": "t@example.invalid",
        }
        remote = self.root / "remote.git"
        self.git("init", "-q", "--bare", "-b", "main", str(remote), cwd=self.root)
        self.git("init", "-q", "-b", "main")
        self.git("remote", "add", "origin", str(remote))

    def tearDown(self):
        self.tmp.cleanup()

    def git(self, *args, cwd=None):
        return subprocess.run(
            ["git", *args], cwd=cwd or self.brain, env=self.env, check=True, capture_output=True, text=True
        ).stdout

    def seed(self, plant, indexed=()):
        """plant: {name: (project copy, brain copy)}. Commits and pushes the brain side."""
        for name, (project, brain) in plant.items():
            (self.proj / name).write_text(project, encoding="utf-8")
            (self.mem / name).write_text(brain, encoding="utf-8")
        (self.mem / "INDEX_demo.md").write_text("".join(f"- [x]({n})\n" for n in indexed), encoding="utf-8")
        self.git("add", "memory")
        self.git("commit", "-q", "-m", "seed")
        self.git("push", "-q", "-u", "origin", "main")
        return self.remote_head()

    def remote_head(self):
        return self.git("ls-remote", "origin", "main").split()[0]

    def push(self, env=None):
        return subprocess.run(
            ["bash", str(REFS / "push-protocol.sh"), str(self.proj), "demo"],
            env=env or self.env, capture_output=True, text=True,
        )

    def text(self, base, name):
        return (base / name).read_text(encoding="utf-8")

    def assertRun(self, run, code):
        self.assertEqual(run.returncode, code, run.stdout + run.stderr)

    def test_case1_brain_meta_resolved_brain_to_project(self):
        plant = {
            "meta_lines.md": (NOTE, with_consolidation(NOTE)),
            "meta_frontmatter.md": (NO_FM, with_frontmatter(NO_FM)),
            "indexed_meta.md": (NOTE, with_consolidation(NOTE)),  # used to be overwritten brain-side
        }
        self.seed(plant, indexed=["indexed_meta.md"])
        run = self.push()
        self.assertRun(run, 0)
        self.assertIn("3 nota(s) trazida(s) do brain", run.stdout)
        for name, (_, brain) in plant.items():
            self.assertEqual(self.text(self.proj, name), brain)
            self.assertEqual(self.text(self.mem, name), brain)

    def test_case2_project_newer_resolved_project_to_brain(self):
        seed = self.seed({"project_newer.md": (edited(NOTE), NOTE)})
        run = self.push()
        self.assertRun(run, 0)
        self.assertIn("project_newer.md: project to brain", run.stdout)
        self.assertEqual(self.text(self.mem, "project_newer.md"), edited(NOTE))
        self.assertNotEqual(self.remote_head(), seed)

    def test_case3_real_conflicts_block_and_are_all_listed(self):
        seed = self.seed({
            "conflict_a.md": (NOTE, NOTE.replace("line one", "line 1")),
            "conflict_b.md": (edited(NOTE), with_consolidation(NOTE)),
        })
        run = self.push()
        self.assertRun(run, 1)
        self.assertIn("BLOCKED", run.stderr)
        self.assertIn("conflict_a.md: brain modified", run.stderr)
        self.assertIn("conflict_b.md: project modified is later but copying would drop", run.stderr)
        self.assertEqual(self.remote_head(), seed, "a blocked run pushed")
        self.assertEqual(self.text(self.mem, "conflict_b.md"), with_consolidation(NOTE))

    def test_indexed_conflict_still_overwrites_and_says_so(self):
        self.seed({"ours.md": (NOTE, NOTE.replace("line one", "line 1"))}, indexed=["ours.md"])
        run = self.push()
        self.assertRun(run, 0)
        self.assertIn("ours.md: in INDEX_demo.md, overwriting the brain copy", run.stdout)
        self.assertEqual(self.text(self.mem, "ours.md"), NOTE)

    def test_failing_python_falls_back_to_the_old_guard(self):
        self.seed({
            "meta_lines.md": (NOTE, with_consolidation(NOTE)),
            "indexed_meta.md": (NOTE, with_consolidation(NOTE)),
        }, indexed=["indexed_meta.md"])
        fake = self.root / "bin"
        fake.mkdir()
        (fake / "python3").write_text("#!/bin/sh\nexit 127\n")
        (fake / "python3").chmod(0o755)
        run = self.push(env={**self.env, "PATH": f"{fake}{os.pathsep}{self.env['PATH']}"})
        self.assertRun(run, 1)
        self.assertIn("meta_lines.md: collision.py failed", run.stderr)
        self.assertEqual(self.text(self.proj, "meta_lines.md"), NOTE)  # nothing brought back
        self.assertEqual(self.text(self.mem, "indexed_meta.md"), NOTE)  # old overwrite of our own copy


if __name__ == "__main__":
    unittest.main()
