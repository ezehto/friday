# ADR-019 Backup and recovery of local state

- Status: Proposed (new in the architecture set, 2026-12-02; not decided)
- Origin: Fills a gap: the design defines purge and reset but no backup or restore. Listed as P8.
- Design id: none (new, ADR-19)

## Decision

Back up Friday's and the companion's SQLite databases with SQLite's online backup, automatically before each migration and on demand, into a 0700 folder on the Linux filesystem that is outside the repo and never synced. Backups honour D17: no payload body is kept past its class limit (7 days for work, 30 for personal), measured from the payload's own `created_at`, not from the backup time. In practice `make backup` and `friday-host backup` delete every backup older than 7 days, and each purge command (`traces purge`, `conversations purge`, `friday-host proposals purge`) also deletes or rewrites the backups that hold the purged rows. The pre-migration copies in `/data/backups/` are owned by the backend, capped at the 3 most recent, and fall under the same 7-day rule.

Restore (with the stack stopped): restore both databases from the same backup point, never one side's proposals without the other; before serving, set every non-terminal proposal on both sides (`pending`, `executing`) to `expired`; append an audit row `restored_from=<backup id, time>` on both sides. Audit rows written after the backup are lost unless the owner exports them first; the runbook step offers that export.

## Context

The Friday database holds the audit log, proposals, conversations, boards, settings and traces; the companion database holds its own audit of host actions. A bad migration or a lost volume would lose them. The vault, claude-mem and git need no Friday backup, because Friday is not their source of truth. Retention rules (D17) apply to any copy of payloads.

## Options

- No backup: accept loss and rebuild an empty database
- Stop the stack and copy the volume with a one-off container
- SQLite online backup while running, by a Makefile target that runs a one-off container with the volume and a host backup folder, plus a pre-migration copy inside the volume

## Recommended approach

The third option: `make backup` (one-off container, not the read-only `friday` CLI, so S-N2 holds) and `friday-host backup` for the companion; the backend writes a pre-migration copy to `/data/backups/` before applying a new migration; restore is a documented runbook step with the stack stopped.

## Reasoning

Online backup gives a consistent copy without downtime; a pre-migration copy makes every schema change reversible; deleting backups at 7 days and on purge keeps D17 true for copies, because no work payload in a backup can then outlive its limit; personal payloads are lost from backups earlier than D17 requires, which is the safe side.

## Trade-offs

A 7-day recovery window only, which also sets the rollback window of ADR-023; the pre-migration copy sits in the same `friday-data` volume, so it protects against a bad migration but not against losing the volume; `make backup` is manual, so a lost volume loses everything since the owner last ran it; another local copy of work content (same machine, same protections); restore loses audit rows written after the backup unless exported; the exact SQLite backup calls on a WAL database through a volume mount are unverified until built.

## When to revisit

The owner wants longer history (then purge payload bodies inside backups by `created_at` instead of deleting whole backups), wants a scheduled backup, or Friday moves to another machine.
