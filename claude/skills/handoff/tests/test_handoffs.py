"""Tests for bin/handoffs: the SessionStart hook output and the one-shot resume mark (virar).

Run: python3 -m unittest discover -s handoff/tests
Stdlib only. Every case runs the script in a subprocess with a temp HOME and a temp cwd that is
not a git repo, so the project is the cwd name and nothing outside the temp dir is touched.
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "bin" / "handoffs"
HOST = "local_abc"
STEM = "2026-12-24-demo"


class HandoffsTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = pathlib.Path(tmp.name)
        self.cwd = root / "proj"
        self.cwd.mkdir()
        base = root / ".claude" / "handoffs"
        self.pasta = base / "proj"
        self.pasta.mkdir(parents=True)
        self.handoff = self.pasta / f"{STEM}.md"
        self.handoff.write_text("# Demo\n")
        self.marca = base / ".retomar" / HOST
        self.env = {**os.environ, "HOME": str(root), "CLAUDE_CODE_HOST_SESSION_ID": HOST,
                    "GIT_CEILING_DIRECTORIES": str(root.resolve())}
        for var in ("GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE"):
            self.env.pop(var, None)

    def run_cmd(self, *args, source=None, env=None, stdin=None):
        if stdin is None:
            stdin = json.dumps({"source": source}) if source else ""
        return subprocess.run([sys.executable, str(SCRIPT), *args], cwd=self.cwd, env=env or self.env,
                              input=stdin, capture_output=True, text=True, encoding="utf-8", timeout=10)

    def hook(self, source=None):
        r = self.run_cmd("hook", source=source)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout

    def virar(self):
        r = self.run_cmd("virar", "demo")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, f"marcado: esta sessao retoma {STEM} depois de limpa\n")

    def plain(self):
        return (f"HANDOFFS ABERTOS em proj (escolha com /retomar N; nao assuma qual e o desta sessao):\n"
                f"1) {STEM} | Demo\n")

    def assert_resumes(self, out):
        saida = json.loads(out)["hookSpecificOutput"]
        self.assertEqual(saida["hookEventName"], "SessionStart")
        self.assertEqual(saida["initialUserMessage"], f"/retomar {STEM}")
        self.assertIn(self.plain().strip(), saida["additionalContext"])
        self.assertIn("/virar-sessao", saida["additionalContext"])

    def test_without_mark_prints_plain_list_and_does_not_wait_for_stdin(self):
        # stdin is a pipe that stays open: reading it would hang until the timeout
        r, w = os.pipe()
        self.addCleanup(os.close, w)
        self.addCleanup(os.close, r)
        res = subprocess.run([sys.executable, str(SCRIPT), "hook"], cwd=self.cwd, env=self.env,
                             stdin=r, capture_output=True, text=True, timeout=10)
        self.assertEqual((res.returncode, res.stdout), (0, self.plain()))

    def test_startup_resumes_once(self):
        self.virar()
        self.assert_resumes(self.hook("startup"))
        self.assertFalse(self.marca.exists())
        self.assertEqual(self.hook("startup"), self.plain())

    def hook_with_unlink(self, unlink):
        """Run the hook on a clear, with Path.unlink replaced by the given lambda."""
        code = (
            "import pathlib, runpy, sys\n"
            f"pathlib.Path.unlink = {unlink}\n"
            "sys.argv = sys.argv[1:]\n"
            "runpy.run_path(sys.argv[0], run_name='__main__')\n"
        )
        r = subprocess.run([sys.executable, "-c", code, str(SCRIPT), "hook"],
                           input=json.dumps({"source": "clear"}), env=self.env, cwd=self.cwd,
                           capture_output=True, text=True, encoding="utf-8", timeout=10)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout

    def test_two_hooks_at_once_resume_only_once(self):
        # On macOS two processes can both unlink the same mark without an error: here unlink removes nothing.
        keep = "lambda *a, **k: None"
        self.virar()
        self.assert_resumes(self.hook_with_unlink(keep))
        self.assertNotIn("initialUserMessage", self.hook_with_unlink(keep))

    def test_cleanup_failure_still_resumes(self):
        fail = "lambda *a, **k: (_ for _ in ()).throw(PermissionError())"
        self.virar()
        self.assert_resumes(self.hook_with_unlink(fail))
        self.assertEqual(self.hook_with_unlink(fail), self.plain())

    def test_clear_resumes(self):
        self.virar()
        self.assert_resumes(self.hook("clear"))

    def test_resume_and_compact_ignore_but_consume(self):
        for source in ("resume", "compact"):
            with self.subTest(source=source):
                self.virar()
                self.assertEqual(self.hook(source), self.plain())
                self.assertFalse(self.marca.exists())

    def age_mark(self, horas):
        old = time.time() - horas * 3600
        os.utime(self.marca, (old, old))

    def test_mark_honoured_at_23h(self):
        self.virar()
        self.age_mark(23)
        self.assert_resumes(self.hook("startup"))

    def test_mark_expired_at_25h_is_deleted(self):
        self.virar()
        self.age_mark(25)
        self.assertEqual(self.hook("startup"), self.plain())
        self.assertFalse(self.marca.exists())

    def test_run_by_hand_leaves_the_mark(self):
        self.virar()
        for stdin in ("", "garbage", "[1]", "{}", '{"source": 1}'):
            with self.subTest(stdin=stdin):
                r = self.run_cmd("hook", stdin=stdin)
                self.assertEqual((r.returncode, r.stdout), (0, self.plain()))
                self.assertTrue(self.marca.exists())

    def test_mark_of_another_session_is_left_alone(self):
        self.virar()
        other = {**self.env, "CLAUDE_CODE_HOST_SESSION_ID": "local_other"}
        r = self.run_cmd("hook", source="startup", env=other)
        self.assertEqual(r.stdout, self.plain())
        self.assertTrue(self.marca.exists())

    def test_mark_of_another_project_is_ignored_and_kept(self):
        self.virar()
        self.marca.write_text(json.dumps({"proj": "outro", "stem": STEM}))
        self.assertEqual(self.hook("startup"), self.plain())
        self.assertTrue(self.marca.exists())

    def test_so_marca_is_silent(self):
        def quiet_hook():
            r = self.run_cmd("hook", "--so-marca", source="startup")
            self.assertEqual(r.returncode, 0, r.stderr)
            return r.stdout

        self.assertEqual(quiet_hook(), "")
        self.virar()
        self.assert_resumes(quiet_hook())
        self.virar()
        self.age_mark(25)
        self.assertEqual(quiet_hook(), "")
        self.assertFalse(self.marca.exists())

    def test_resumes_when_stdio_is_not_utf8(self):
        self.handoff.write_text("# Fase 1 \u2192 fase 2\n", encoding="utf-8")
        self.virar()
        payload = json.dumps({"source": "startup", "cwd": "/home/\u00c1lvaro"}, ensure_ascii=False)
        r = self.run_cmd("hook", stdin=payload, env={**self.env, "PYTHONIOENCODING": "cp1252"})
        self.assertEqual(r.returncode, 0, r.stderr)
        saida = json.loads(r.stdout)["hookSpecificOutput"]
        self.assertEqual(saida["initialUserMessage"], f"/retomar {STEM}")
        self.assertIn("Fase 1 \u2192 fase 2", saida["additionalContext"])

    def test_cancel(self):
        self.virar()
        for esperado in ("marca cancelada\n", "sem marca\n"):
            r = self.run_cmd("virar", "--cancelar")
            self.assertEqual((r.returncode, r.stdout), (0, esperado))
        self.assertEqual(self.hook("startup"), self.plain())
        env = dict(self.env)
        env.pop("CLAUDE_CODE_HOST_SESSION_ID")
        r = self.run_cmd("virar", "--cancelar", env=env)
        self.assertEqual((r.returncode, r.stdout), (0, "sem marca\n"))

    def test_exact_stem_wins_over_longer_sibling(self):
        longer = self.pasta / f"{STEM}-12.md"
        longer.write_text("# Outro\n")
        r = self.run_cmd("path", STEM)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(pathlib.Path(r.stdout.strip()).resolve(), self.handoff.resolve())
        self.assertEqual(self.run_cmd("virar", STEM).returncode, 0)
        self.assertEqual(json.loads(self.marca.read_text())["stem"], STEM)
        self.assertNotEqual(self.run_cmd("path", "demo").returncode, 0)

    def test_same_stem_named_and_auto_stays_ambiguous(self):
        (self.pasta / "auto").mkdir()
        (self.pasta / "auto" / f"{STEM}.md").write_text("# Auto\n")
        self.assertNotEqual(self.run_cmd("path", STEM).returncode, 0)

    def test_archived_handoff_falls_back_to_plain_list(self):
        self.virar()
        self.assertEqual(self.run_cmd("done", "demo").returncode, 0)
        self.assertEqual(self.hook("startup"), "")

    def test_malformed_mark_never_breaks_the_hook(self):
        self.marca.parent.mkdir(parents=True)
        for bruto in (b"{not json", b"[1]", b"\xff\xfe"):
            with self.subTest(bruto=bruto):
                self.marca.write_bytes(bruto)
                self.assertEqual(self.hook("startup"), self.plain())
                self.assertFalse(self.marca.exists())

    def test_virar_refuses_number(self):
        r = self.run_cmd("virar", "1")
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse(self.marca.exists())

    def test_virar_without_session_id_points_to_retomar(self):
        for valor in (None, "../x"):
            with self.subTest(valor=valor):
                env = dict(self.env)
                env.pop("CLAUDE_CODE_HOST_SESSION_ID")
                if valor:
                    env["CLAUDE_CODE_HOST_SESSION_ID"] = valor
                r = self.run_cmd("virar", "demo", env=env)
                self.assertNotEqual(r.returncode, 0)
                self.assertIn(f"/retomar {STEM}", r.stderr)
                self.assertFalse(self.marca.parent.exists())


if __name__ == "__main__":
    unittest.main()
