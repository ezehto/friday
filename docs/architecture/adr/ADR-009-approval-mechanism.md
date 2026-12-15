# ADR-009 Approval mechanism

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20; amended 2026-12-15 and 2026-12-16, see Amendment)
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

## Amendment (2026-12-15)

The decision above is unchanged. Owner decision of 2026-12-15 (P24, [ADR-025](ADR-025-provider-neutral-runtime-contract.md)): where "Recommended approach" names `can_use_tool` as the deny-by-default gate, the authoritative gate is the execution wrapper's allowlist check, which works for every runtime. `can_use_tool` stays as an extra layer for the Claude runtime. The wrapper arrives in L6.

## Amendment (2026-12-16)

Owner decision of 2026-12-16 (P30): when the owner retries a failed Claude request on a local model, the proposals of the earlier runs of that chain stay as they are. If the retry calls a tool that already created a proposal, the wrapper creates nothing and returns the existing id with its real status. The rules are in [tasks-and-workflows.md](../tasks-and-workflows.md), "Retry on local". The approval and execution mechanism above is unchanged.
