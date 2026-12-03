# ADR-016 Event bus

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-16

## Decision

One in-process asyncio publish/subscribe bus, not persisted.

## Context

Approvals, runs, hook messages, board changes and alerts change state that several parts must react to.

## Options

- Direct calls between services
- An in-process bus
- Redis pub/sub or a broker
- Polling SQLite

## Recommended approach

In-process bus.

## Reasoning

Publishers stay independent of the broadcaster, trace, task-state and outcome subscribers, with no new service; durable state already lives in SQLite rows. Events carry ids, kinds and fixed labels, never content, and no subscriber causes a side effect (S-N9).

## Trade-offs

Events are lost on restart (the startup reconcile rebuilds state); one process only.

## When to revisit

A second process needs the events, or automation (L19) needs events that survive restarts.
