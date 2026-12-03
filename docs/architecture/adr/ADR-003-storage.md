# ADR-003 Storage

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-3

## Decision

SQLite in WAL mode via aiosqlite, numbered SQL migrations, file on the `friday-data` named volume.

## Context

Operational state for one user and one process.

## Options

- SQLite
- Postgres in Docker
- Files

## Recommended approach

SQLite.

## Reasoning

As written in the design: zero services, Docker is unavailable in WSL (verified), easy backup and purge.

## Trade-offs

One writer, no network access, hand-written migrations.

## When to revisit

A second process writes, traces pass 1 GB, or full-text search over traces is needed (try SQLite FTS5 first).

## Note

Flagged contradiction, not applied: the reason "Docker is unavailable in WSL (verified)" conflicts with D19 and with the verified fact that Docker 28.3.2 and Compose v2.39.1 are available (2026-11-20). The L3 plan (Task 17) replaces it with "zero extra services; one process". The decision itself is unaffected. See P6 in the index.
