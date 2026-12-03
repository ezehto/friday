# ADR-001 Runtime

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: DECIDED by the owner (D1). Since D12 this ADR covers the lean agent; ADR-13 covers the hybrid split.
- Design id: ADR-1

## Decision

Friday-owned FastAPI core, agent loop on the Claude Agent SDK for Python with the subscription login.

## Context

An agent loop is needed without API billing, while keeping control and measurement in Friday.

## Options

- Thin shell around full Claude Code (`claude -p` with the owner's settings for every request)
- Raw Messages API loop owned by Friday
- LangGraph or another agent framework
- Agent SDK under a Friday core

## Recommended approach

Agent SDK under a Friday core (DECIDED).

## Reasoning

No API key, in-process tools, per-query options, documented usage and cost fields. The shell pays the full setup's baseline on every request and leaves Friday owning nothing it can measure. The Messages API has no subscription path (verified 2026-11-20). A framework adds abstraction with no measurable benefit for one user. Exit path: setting `ANTHROPIC_API_KEY` switches the same code to pay-per-token billing and nothing else changes (verified 2026-11-20 from SDK docs).

## Trade-offs

Depends on a CLI subprocess and on headless flags without a stability guarantee. Subscription use for a self-built program is a gray area accepted by the owner. Usage shares the plan limits. Isolation from the owner's plugins and hooks is unverified until L4 (A11).

## When to revisit

The SDK drops subscription login, `--bare` becomes the default and breaks it, plan limits block daily work, or Friday is shared with anyone else. Then set `ANTHROPIC_API_KEY`.
