#!/usr/bin/env python3
"""model_pricing.py: Claude API list prices for local cost estimates (stdlib only).

Shared by hooks/session-cost-telemetry.sh and scripts/token_baseline.py so the two
never drift apart again. Prices are USD per million tokens, Claude API list price.
Update RATES when Anthropic changes pricing; the self-check (`python3 model_pricing.py`)
prints the resolved row for a few known ids.

Cache writes are split by TTL: Claude Code writes almost all of its cache with the 1h
TTL (usage.cache_creation.ephemeral_1h_input_tokens), which costs 2x input, while the
API default 5m TTL costs 1.25x input. Pricing every write at the 5m rate undercounts.

Usage from Python:
    import model_pricing as mp
    parts = mp.usage_parts(message["usage"])   # (input, output, cw_5m, cw_1h, cache_read)
    usd = mp.cost(message["model"], *parts)     # None when the model is unknown
"""
import re

# (family, major, minor) -> (input, output, cache_write_5m, cache_write_1h, cache_read)
# minor None is the bare "<family>-<major>" id and the fallback for unknown minors.
_FABLE_5_2 = (8.0, 40.0, 10.0, 16.0, 0.20)
_FABLE_5_1 = (10.0, 50.0, 12.5, 20.0, 0.25)
_FABLE_5 = (10.0, 50.0, 12.5, 20.0, 1.00)
_OPUS_4X = (5.0, 25.0, 6.25, 10.0, 0.50)
_OPUS_4 = (15.0, 75.0, 18.75, 30.0, 1.50)
_SONNET_4 = (3.0, 15.0, 3.75, 6.0, 0.30)

RATES = {
    ("fable", 5, 2): _FABLE_5_2,
    ("fable", 5, 1): _FABLE_5_1,
    ("fable", 5, None): _FABLE_5,
    ("mythos", 5, 2): _FABLE_5_2,
    ("mythos", 5, 1): _FABLE_5_1,
    ("mythos", 5, None): _FABLE_5,
    ("opus", 5, 6): (4.0, 20.0, 5.0, 8.0, 0.20),
    ("opus", 5, 5): (4.0, 20.0, 5.0, 8.0, 0.20),
    ("opus", 5, None): _OPUS_4X,
    ("opus", 4, 8): _OPUS_4X,
    ("opus", 4, 7): _OPUS_4X,
    ("opus", 4, 6): _OPUS_4X,
    ("opus", 4, 5): _OPUS_4X,
    ("opus", 4, 1): _OPUS_4,
    ("opus", 4, None): _OPUS_4,
    ("sonnet", 5, 6): (2.0, 10.0, 2.5, 4.0, 0.10),
    ("sonnet", 5, 5): (2.0, 10.0, 2.5, 4.0, 0.10),
    ("sonnet", 5, None): (2.0, 10.0, 2.5, 4.0, 0.20),
    ("sonnet", 4, None): _SONNET_4,
    ("haiku", 5, 5): (0.10, 0.50, 0.125, 0.20, 0.01),
    ("haiku", 4, 5): (1.0, 5.0, 1.25, 2.0, 0.10),
}

# "claude-opus-5-5", "claude-opus-4-5-20251101", "claude-fable-5-2[1m]", "us.anthropic.claude-sonnet-5".
# Major and minor are 1-2 digits not followed by another digit, so a date suffix is never read as a version.
_ID = re.compile(r"(fable|mythos|opus|sonnet|haiku)-(\d{1,2})(?!\d)(?:-(\d{1,2})(?!\d))?")


def parse(model):
    """'claude-opus-5-5' -> ('opus', 5, 5); None when the id is not a known Claude family."""
    m = _ID.search((model or "").lower())
    if not m:
        return None
    return m.group(1), int(m.group(2)), (int(m.group(3)) if m.group(3) else None)


def rates(model):
    """Rate tuple for a model id, or None when it is unknown (never guess a price)."""
    key = parse(model)
    if key is None:
        return None
    fam, major, minor = key
    return RATES.get((fam, major, minor)) or RATES.get((fam, major, None))


def usage_parts(usage):
    """(input, output, cache_write_5m, cache_write_1h, cache_read) from a message usage dict.

    Without the per-TTL breakdown every cache write is treated as 5m (the API default).
    """
    def n(v):
        try:
            return int(v or 0)
        except (TypeError, ValueError):
            return 0
    inp = n(usage.get("input_tokens"))
    out = n(usage.get("output_tokens"))
    cread = n(usage.get("cache_read_input_tokens"))
    cw_total = n(usage.get("cache_creation_input_tokens"))
    cc = usage.get("cache_creation")
    cw_1h = n(cc.get("ephemeral_1h_input_tokens")) if isinstance(cc, dict) else 0
    cw_1h = min(cw_1h, cw_total) if cw_total else cw_1h
    cw_5m = max(cw_total - cw_1h, 0)
    return inp, out, cw_5m, cw_1h, cread


def cost(model, inp, out, cw_5m, cw_1h, cread):
    """USD for one usage record, or None when the model has no known price."""
    r = rates(model)
    if r is None:
        return None
    return (inp * r[0] + out * r[1] + cw_5m * r[2] + cw_1h * r[3] + cread * r[4]) / 1e6


if __name__ == "__main__":
    for mid in ("claude-opus-5-5", "claude-opus-4-5-20251101", "claude-fable-5-2[1m]",
                "claude-sonnet-5", "claude-sonnet-4-6", "claude-haiku-4-5-20251001", "gpt-5"):
        print(f"{mid:30} {rates(mid)}")
