"""Manual, read-only bridge. Only the trusted launcher selects files and scope."""
import argparse
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

try:
    from lorekite_handoff import validate
    from lorekite_memory_files import MemoryFiles
except ImportError:
    sys.exit("The pinned LoreKite handoff extra is required for memory verification.")


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def transfer(args):
    document = validate(sys.stdin.buffer.read(16385))
    if (document["id"] != args.handoff_id or
            document["scope"] != {"project_id": args.project, "workspace": args.workspace}):
        raise ValueError
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    if not document["created_at"] <= now < document["expires_at"]:
        raise ValueError
    if not args.manifest.is_absolute() or args.manifest.is_symlink():
        raise ValueError
    with args.manifest.open("rb") as stream:
        raw = stream.read(65537)
    if len(raw) > 65536:
        raise ValueError

    def unique(pairs):
        if len(dict(pairs)) != len(pairs):
            raise ValueError
        return dict(pairs)

    manifest = json.loads(raw, object_pairs_hook=unique)
    if not isinstance(manifest, dict) or set(manifest) != {"client", "scope", "workspace", "files"}:
        raise ValueError
    if not isinstance(manifest["files"], list) or not all(isinstance(p, list) for p in manifest["files"]):
        raise ValueError
    if manifest["workspace"] != args.workspace:
        raise ValueError
    approved = MemoryFiles(args.manifest.parent, manifest["client"], manifest["scope"],
                           tuple(tuple(pair) for pair in manifest["files"]))

    def lookup(instant):
        hit = approved.resolve_at(args.record, client=args.client, scope=args.project, as_of=instant)
        if not hit or hit.record["type"] != "decision":
            raise ValueError
        return {"id": hit.record["id"], "as_of": instant, "file": hit.filename,
                "sha256": hit.sha256, "source": hit.record["sources"][0]}

    original = lookup(args.at)
    # Keep the closed handoff.v1 schema. Only a compact pointer crosses devices.
    pointer = "memory.v1 {id} {as_of} {file} sha256:{sha256}".format(**original)
    citations = [d for d in document["decisions"] if d["summary"].startswith("memory.v1 ")]
    expected = {"summary": pointer, "evidence": []}
    if args.action == "attach":
        if citations or args.as_of is not None:
            raise ValueError
        document["decisions"].append(expected)
        payload = encode(document)
        validate(payload)
        return payload
    if citations != [expected] or not args.as_of:
        raise ValueError
    current = lookup(args.as_of)
    report = encode({"cited": original, "effective": current,
                     "changed": current["id"] != original["id"]})
    if len(report) > 2048:
        raise ValueError
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("attach", "verify"))
    parser.add_argument("--manifest", type=Path, required=True)
    for field in ("client", "project", "workspace", "handoff-id", "record", "at"):
        parser.add_argument("--" + field, required=True)
    parser.add_argument("--as-of")
    try:
        sys.stdout.buffer.write(transfer(parser.parse_args()))
    except (OSError, KeyError, ValueError, TypeError, RecursionError):
        sys.exit("No verified decision. Check scope, dates, citation, limits and approved snapshot.")
