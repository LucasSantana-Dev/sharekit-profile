#!/usr/bin/env bash
# session-cost-telemetry.sh: SessionEnd. Captures THIS session's token usage + estimated API-list cost
# from the transcript and its subagent transcripts, and appends one row to
# ~/.claude/metrics/sessions.jsonl (the series harness-metrics.py rolls up into 7-day spend).
# Silent, never blocks (exit 0). Per-model breakdown so down-tiering shows up as $.
#
# Each row is CUMULATIVE for the session: SessionEnd fires again on every resume, so consumers must
# keep only the latest row per session_id (harness-metrics.py does). Usage is deduped by
# (message.id, requestId) because Claude Code repeats the usage block on every content block of one
# API response. Prices come from scripts/model_pricing.py (1h vs 5m cache-write split); when that
# file is missing the hook writes nothing rather than a wrong number.
set -uo pipefail
HOOK_JSON=$(cat); [ -n "$HOOK_JSON" ] || exit 0   # robust to no-trailing-newline stdin
mkdir -p "$HOME/.claude/metrics"
PRICING_DIR="$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)/scripts"

printf '%s' "$HOOK_JSON" | PRICING_DIR="$PRICING_DIR" python3 -I -X utf8 -c '
import sys, json, os, time, glob
sys.path.insert(0, os.environ.get("PRICING_DIR", ""))
sys.path.insert(1, os.path.expanduser("~/.claude/scripts"))
try:
    import model_pricing as mp
except Exception:
    sys.exit(0)
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
tp = d.get("transcript_path") or ""
sid = d.get("session_id") or ""
cwd = d.get("cwd") or ""
if not tp or not os.path.exists(tp):
    sys.exit(0)

files = [tp]
if tp.endswith(".jsonl"):
    files += sorted(glob.glob(os.path.join(tp[:-6], "subagents", "*.jsonl")))

seen = set()
per_model = {}   # model -> [in, out, cw_5m, cw_1h, cread]
for path in files:
    try:
        fh = open(path, errors="ignore")
    except OSError:
        continue
    with fh:
        for line in fh:
            if "\"usage\"" not in line:
                continue
            try: r = json.loads(line)
            except Exception: continue
            if not isinstance(r, dict): continue
            msg = r.get("message")
            if not isinstance(msg, dict): continue
            u = msg.get("usage")
            if not isinstance(u, dict): continue
            model = msg.get("model") or "unknown"
            if model == "<synthetic>": continue
            key = (msg.get("id"), r.get("requestId"))
            if key == (None, None):
                key = ("uuid", r.get("uuid")) if r.get("uuid") else None
            if key is not None:
                if key in seen: continue
                seen.add(key)
            a = per_model.setdefault(model, [0, 0, 0, 0, 0])
            for i, v in enumerate(mp.usage_parts(u)):
                a[i] += v

if not per_model:
    sys.exit(0)

tot = [0, 0, 0, 0, 0]
cost = 0.0; by_model = {}; unpriced = []
for model, parts in per_model.items():
    for i, v in enumerate(parts):
        tot[i] += v
    c = mp.cost(model, *parts)
    if c is None:
        unpriced.append(model); c = 0.0
    cost += c
    i, o, cw5, cw1, cr = parts
    by_model[model] = {"in": i, "out": o, "cache_write": cw5 + cw1, "cache_write_1h": cw1,
                       "cache_read": cr, "est_cost_usd": round(c, 4)}

i, o, cw5, cw1, cr = tot
row = {
    "ts": time.time(),
    "session_id": sid,
    "cwd": cwd,
    "input_tokens": i, "output_tokens": o,
    "cache_write_tokens": cw5 + cw1, "cache_write_1h_tokens": cw1, "cache_read_tokens": cr,
    "total_tokens": i + o + cw5 + cw1 + cr,
    "est_cost_usd": round(cost, 4),
    "pricing": "api-list-v2",
    "by_model": by_model,
}
if unpriced:
    row["unpriced_models"] = sorted(unpriced)
with open(os.path.expanduser("~/.claude/metrics/sessions.jsonl"), "a") as f:
    f.write(json.dumps(row) + "\n")
' 2>/dev/null
exit 0
