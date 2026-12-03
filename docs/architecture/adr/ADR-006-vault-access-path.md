# ADR-006 Vault access path

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Reads: Design call. Writes: DECIDED by the owner (D7).
- Design id: ADR-6

## Decision

Read through direct read-only file access in layers; write through `vault_git.py write-note --new` after dashboard approval, new notes only (D7, wording as in the design; see the note).

## Context

Retrieval must be cheap, and writes must follow the owner's second-brain rules.

## Options

- An Obsidian plugin or REST API
- A vector index
- Files plus INDEX
- Claude Code with the vault skill as a worker

## Recommended approach

Files plus INDEX for reads, script verbs for writes.

## Reasoning

The vault is small (99 notes, verified 2026-11-20) and does not need embeddings. The scripts carry the secret scan and conventions. A Claude Code worker per write would cost a full session baseline.

## Trade-offs

Keyword ranking can miss synonyms. Friday depends on the script's CLI and staging rules (A8): the note text lives in the proposal and a fresh staging file is written at execute time. INDEX.md needs a separate `index` run (D16), and inbox captures never appear in it.

## When to revisit

The vault passes about 500 notes, or measured recall misses in the eval set exceed 10 percent (then add a local embedding index built from the vault, derived and disposable), or the script changes its staging rules.

## Note

D7 says "after dashboard approval"; since D26 every host action, including a vault write, is confirmed on the companion's page. The architecture applies D26. Restating D7 is P14 in the index.
