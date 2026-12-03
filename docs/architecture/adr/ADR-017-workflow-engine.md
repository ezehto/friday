# ADR-017 Workflow engine

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-17

## Decision

No workflow engine in the MVP. A workflow is a capability with a prompt fragment and tools, run by the lean agent, plus the approval pipeline (draft, proposal, execute, verify, record) for anything with side effects, and run rows for handoffs.

## Context

The owner's goal prompt lists a workflow engine in the core.

## Options

- None (capabilities, prompt fragments, approvals, run rows)
- A small engine of saved steps in a SQLite table driven by APScheduler
- Temporal, Prefect or LangGraph

## Recommended approach

None now; the small engine with the automation layer.

## Reasoning

Every MVP workflow is a single request or a run tracked by its own row, the approval pipeline already gives durable multi-step actions, and an engine would have no second caller.

## Trade-offs

No scheduled or multi-request flows until L19; flows that span requests rely on the owner.

## When to revisit

Automation (L19) needs scheduled, multi-step flows that wait on events or survive restarts. Then a SQLite step table with APScheduler, before any external engine.
