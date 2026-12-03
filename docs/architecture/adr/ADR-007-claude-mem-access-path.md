# ADR-007 claude-mem access path

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-7

## Decision

HTTP adapter to the local claude-mem worker, reached through the companion's read proxy; the MCP endpoint only for `work_state`.

## Context

Read past sessions and tasks cheaply and safely.

## Options

- Pass claude-mem's MCP server to the SDK
- HTTP adapter
- Read its SQLite directly

## Recommended approach

HTTP adapter.

## Reasoning

Friday controls schemas, envelopes, class labels and redaction. Passing the MCP server would expose all its tool schemas and skip the envelope and labels. Reading the database directly would couple Friday to internal tables.

## Trade-offs

Response shapes are unverified (A3) and could change between versions.

## When to revisit

`make contract` breaks on a claude-mem upgrade, or claude-mem publishes a stable client.
