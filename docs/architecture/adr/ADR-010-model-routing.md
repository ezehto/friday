# ADR-010 Model routing

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20; amended 2026-12-15, see Amendment)
- Origin: Design call, adopted with the design.
- Design id: ADR-10

## Decision

`sonnet` for the main loop and subagents, `haiku` for the summary call only. Nothing else is routed until an eval justifies it.

## Context

Lower cost and latency without losing quality.

## Options

- One model
- A router model per request
- Static per-role models

## Recommended approach

Static per role, measured.

## Reasoning

A router call adds tokens and latency to every request. Static roles are measurable with the eval set.

## Trade-offs

On the subscription, savings show up as plan-limit headroom, not money.

## When to revisit

Per role, when the eval set shows `haiku` matching `sonnet` on that role's scenarios (same pass rate, under 10 percent difference in widget correctness) over 20 runs.

## Amendment (2026-12-15)

The decision above is unchanged, and no default moves. Owner decision of 2026-12-15 (P26, [ADR-026](ADR-026-role-to-model-resolver.md)): the bar in "When to revisit" (same pass rate, under 10 percent difference in widget correctness, over 20 runs) applies to any pair of models, not only `haiku` against `sonnet`, and a default changes only by the owner's decision. Models are named as `provider:model`; a value with no colon means Claude.
