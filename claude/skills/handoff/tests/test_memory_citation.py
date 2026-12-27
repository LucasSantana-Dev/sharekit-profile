"""Optional offline smoke with the pinned LoreKite extra and synthetic memory fixtures."""
import json
import shutil
import subprocess
import sys
import tempfile
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

SKILL = Path(__file__).resolve().parents[1]


def example(name):
    guide = (SKILL / "references" / name).read_text(encoding="utf-8")
    return json.loads(guide.split("```json\n")[1].split("```")[0])


def smoke(root, fixtures):
    manifest = example("memory.md")
    for name, _ in manifest["files"]:
        shutil.copyfile(fixtures / name, root / name)
    approved = root / "approved.json"
    approved.write_text(json.dumps(manifest))
    doc = example("v1.md")
    hid = str(uuid.uuid4())
    doc.update(id=hid, scope={"project_id": "atlas", "workspace": "backend"},
               objective="Review packing", decisions=[], evidence=[], pending=[], tests=[],
               state={"phase": "review", "completed": []}, next_action="Review sources")
    now = datetime.now(timezone.utc)
    for key, days in (("created_at", -1), ("expires_at", 1)):
        doc[key] = (now + timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")
    cite = [str(SKILL / "bin/memory-citation.py"), "--manifest", str(approved),
            "--client", "demo", "--project", "atlas", "--workspace", "backend",
            "--handoff-id", hid, "--record", "atlas:packing-1", "--at", "2026-02-28T12:00:00Z"]
    queue = ["-m", "lorekite_handoff_cli", "--db", str(root / "queue.sqlite"),
             "--layer", "demo", "--project", "atlas", "--workspace", "backend"]

    def run(args, body, denied=False):
        proc = subprocess.run([sys.executable, "-I", *args], input=json.dumps(body).encode(),
                              capture_output=True, cwd=root, timeout=20)
        if denied:
            assert proc.returncode and not proc.stdout
            return
        assert proc.returncode == 0 and not proc.stderr
        return json.loads(proc.stdout)

    issued = run([*cite, "attach"], doc)
    assert "Use paper sleeves" not in json.dumps(issued)
    assert run([*queue, "emit"], issued)["id"] == hid
    received = run([*queue, "export", hid], None)
    assert received == issued
    verify = [*cite, "verify", "--as-of", "2026-03-01T00:00:00Z"]
    report = run(verify, received)
    assert report["changed"] and report["cited"]["id"] == "atlas:packing-1"
    assert report["effective"]["id"] == "atlas:packing-2"
    assert report["effective"]["source"]["ref"] == "minutes/packing.md#second"
    run(verify, dict(received, id=str(uuid.uuid4())), denied=True)
    run(verify, dict(received, decisions=[]), denied=True)
    altered = json.loads(json.dumps(received))
    altered["decisions"][-1]["summary"] += " forged"
    run(verify, altered, denied=True)
    run([*cite, "attach"], issued, denied=True)
    run([*cite, "attach"], dict(doc, objective="x" * 16384), denied=True)
    for value in ("demo", "backend", "atlas", "atlas:packing-1"):
        run(["other" if x == value else x for x in verify], received, denied=True)
    run([*verify[:-1], "2026-01-01T00:00:00Z"], received, denied=True)
    (root / "previous.md").write_bytes(b"changed")
    run(verify, received, denied=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        smoke(Path(folder).resolve(), Path(sys.argv[1]).resolve())
    print("ok: manual decision citation, CLI export, supersession and refusals")
