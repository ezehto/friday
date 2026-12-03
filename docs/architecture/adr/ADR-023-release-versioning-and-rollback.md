# ADR-023 Release versioning and rollback

- Status: Proposed (new in the architecture set, 2026-12-02; not decided)
- Origin: Fills a gap: D19 says images are versioned per release, but the design defines no release or rollback procedure. Listed as P12.
- Design id: none (new, ADR-23)

## Decision

A release is a git tag `vX.Y.Z` equal to the package version, with images tagged `friday:X.Y.Z` (and `friday-preview:X.Y.Z`) built from that tag. Rollback is: `make down`, restore the pre-migration backup of ADR-019 if the release migrated (both databases from the same point, with ADR-019's restore steps: non-terminal proposals on both sides set to `expired`, a `restored_from` audit row), start the previous image tag. Migrations are forward-only and never edited after release.

## Context

Friday runs only on the owner's PC, with no CD and no hosted environment. The L3 plan already tags `friday:<version>` from the package version.

## Options

- No procedure
- Tags plus image tags plus backup-based rollback
- Down migrations

## Recommended approach

Tags plus image tags plus backup-based rollback.

## Reasoning

Simple, local, and it reuses the backup of ADR-019; down migrations would double the migration work for one user.

## Trade-offs

Rollback loses state written after the backup, including audit rows unless exported first; rollback is possible only within ADR-019's 7-day backup window; old image tags take disk space.

## When to revisit

A second machine runs Friday, or a release needs a data migration that a backup cannot undo.
