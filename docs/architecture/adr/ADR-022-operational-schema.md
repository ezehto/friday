# ADR-022 Operational schema for tables named without columns

- Status: Proposed (new in the architecture set, 2026-12-02; not decided)
- Origin: Fills a gap: the design lists columns for the L3 and L4 tables, runs, proposals, research jobs and links, but names other tables only by purpose. Listed as P11.
- Design id: none (new, ADR-22)

## Decision

Adopt the proposed columns in data.md for `module_settings`, `widgets` (the board), the reference cache, `claude_code_sessions`, `claude_code_hook_events`, the companion's `host_proposals`, the additions to `proposals` (`conversation_id`, `trace_id`, `data_class`, `host_action`, `companion_id`, `error`, `reject_note`), and the run status `error` (a run that Friday could not start or track, beside the design's run statuses), as the starting point for the layer that builds each table.

## Context

The owner's request asks for an initial schema proposal. Each table must carry `data_class` so retention (D17) and the class refusals (D11) can act on it.

## Options

- Leave columns to each layer's plan
- Fix the columns now

## Recommended approach

Fix them now as a proposal; each layer's plan may refine them with a migration and must keep `data_class` on content tables.

## Reasoning

Plans for L6 to L10 can then be written against one shared schema, and reviewers can check retention and labelling across tables before code exists.

## Trade-offs

Columns chosen before the code that uses them may change; changes cost a migration.

## When to revisit

A layer's plan finds a column wrong or missing.

## Note

This need not be an ADR. It could become a reference schema section in data.md that each layer's plan refines, with no decision to record. The owner decides.
