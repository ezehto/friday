# ADR-009 Approval mechanism

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-9

## Decision

Approval-required tools create immutable proposals, and the backend (or the companion, for host actions) executes approved proposals outside the agent loop. The approve action carries the hash from the preview, and execution starts by an atomic compare-and-set.

## Context

Actions need human approval that can take minutes, the model must not be able to approve, and an approval must execute exactly the shown arguments at most once.

## Options

- SDK `can_use_tool` waiting for the owner
- PreToolUse `defer`
- Out-of-loop proposals

## Recommended approach

Out-of-loop proposals, with `can_use_tool` as a deny-by-default gate.

## Reasoning

No process held open, deterministic execution, testable without a model, no reliance on the unread `defer` behaviour, no double execution. `can_use_tool` can stay pending indefinitely (verified 2026-11-20), but holding a loop and a CLI process open for minutes is avoided.

## Trade-offs

The model does not see the execution result in the same run. It arrives as a conversation event in the next turn.

## When to revisit

The SDK documents a durable pending-approval mechanism that holds across restarts.
