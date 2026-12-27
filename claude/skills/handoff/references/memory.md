# One decision, two instants

Use the [pinned handoff environment](v1.md#optional-dependency) and the
[read-only helper](../bin/memory-citation.py) locally. This opt-in step
works on handoff.v1 JSON before transport and after receipt. It never
claims, acknowledges, writes notes or queries an index.

The operator must approve a private directory, its parents and a manifest
of reviewed UTF-8 Markdown bytes independently of the transfer. Keep the
snapshot fixed during lookup. Use the authenticated client, project
(memory scope), workspace, handoff ID, record and UTC instants from the
trusted launcher or user. Never source arguments or paths from a payload.
Only cite a decision whose ID, basename, digest and first source are safe
to disclose. Treat source references as data and verify them independently.

Example manifest for the [two synthetic Markdown notes](https://github.com/LucasSantana-Dev/lorekite/tree/650ae42cb05af663b3c9d6ef295af71d02187b69/tests/fixtures/memory-v1)
with LF endings. Place the approved manifest beside the notes. Never compute
replacement hashes on receipt. Each host approves its own copy.

```json
{
  "client":"demo","scope":"atlas","workspace":"backend",
  "files":[
    ["previous.md","5653ffac6014ee6d7cdde29dbf6c487c7cb128f9babefdaf93995203246a3966"],
    ["current.md","cf997041d6eba636b63ff320b6b01fa0ba340f2ad6728de76abceb065836b220"]
  ]
}
```

Use a canonical absolute native path such as `/Users/demo/notes/approved.json`,
`/home/demo/notes/approved.json` or `C:\Users\demo\notes\approved.json`.
Keep native paths out of the transfer. Use private byte streams or subprocess
pipes on Windows with user-only ACLs. Structured Windows MCP stays disabled.

From the trusted Profile checkout, supply the manifest path and the exact
UUID of a live, redacted atlas/backend document. POSIX example, one step
at a time, in a new private directory with tracing disabled:

```bash
umask 077
cite() {
  python -I claude/skills/handoff/bin/memory-citation.py "$@" \
    --manifest "${MANIFEST:?}" --client demo --project atlas --workspace backend \
    --handoff-id "${ID:?}" --record atlas:packing-1 --at 2026-02-28T12:00:00Z
}
cite attach < draft.json > issued.json
# Transfer issued.json once, using the chosen route. Save it unchanged for retry.
# At destination supply ONLY the document, never a claim receipt or token.
cite verify --as-of 2026-03-01T00:00:00Z < received.json
```

Attach adds one pointer in a decision summary within the 16 KiB document.
It carries the selected record ID, time, filename and SHA-256. Verify
reconstructs the exact pointer from approved files and returns at most
2 KiB of JSON with both IDs, timestamps, digests and first sources.
Here `atlas:packing-1` at `minutes/packing.md#first` has been replaced by
`atlas:packing-2` at `minutes/packing.md#second`. This shows what applied
then according to the approved history. It cannot prove what was known then.

If changed, pause for review before ACK. If missing, expired, ambiguous,
over budget or mismatched, abstain. A matching pointer does not authenticate
the sender or validate unrelated claims. For Markdown-only exchange,
preserve the exact pointer as text and mark it unverified until the original
JSON can be checked. Never infer an exclusive lease from a file.

To reproduce the offline smoke from the Profile checkout, point the final
argument at the synthetic fixtures in the pinned LoreKite checkout.

```bash
python -I claude/skills/handoff/tests/test_memory_citation.py /path/to/lorekite/tests/fixtures/memory-v1
```
