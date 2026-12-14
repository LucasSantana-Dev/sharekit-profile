#!/bin/bash
# Mount guard: fail loud before any brain/RAG op (standards/knowledge-brain.md §1)
# Used by: knowledge-loop Phase 5, rag-curate, sync-memories, recall when search_knowledge is invoked
#
# Exit 0: brain clone reachable. Exit 1: unreachable, surface the BLOCKED line.
# In a cloud session the RAG index never exists (it lives on the local drive), so a
# reachable clone prints a NOTE: recall falls back to grep over the clone, and the
# push goes through push-protocol.sh in PR mode. That is not a blocker.

# shellcheck source=brain-path.sh
. "$(dirname "$0")/brain-path.sh"

# Directory reachability is the real signal: `mount` only lists actual mount points,
# never subdirectories, so grepping mount output false-positives as "unmounted".
if [ ! -d "$BRAIN/.git" ]; then
  if [ "$BRAIN_CLOUD" = 1 ]; then
    echo "BLOCKED: knowledge-brain is not cloned in this cloud session." >&2
    echo "Attach the knowledge-brain repo to the session (or set KNOWLEDGE_BRAIN_DIR); skip push/curate until then." >&2
  else
    echo "BLOCKED: external disk not mounted, knowledge-brain unreachable." >&2
    echo "RAG/vault queries will fail. Surface to user; skip push/curate phases." >&2
  fi
  exit 1
fi

if [ "$BRAIN_CLOUD" = 1 ]; then
  echo "NOTE: cloud session, brain at $BRAIN. RAG index is local-only: recall with grep -ril over $BRAIN/memory; push opens a PR."
fi
