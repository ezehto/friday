# ADR-011 Conversation context ownership

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20; amended 2026-12-15, see Amendment)
- Origin: Design call, adopted with the design.
- Design id: ADR-11

## Decision

A fresh `query()` per request with a Friday-owned summary, task state and the last 4 turns inside the data envelope; requests queued per conversation.

## Context

Keep context across turns at bounded cost, with untrusted content kept labelled.

## Options

- SDK `resume`
- One warm `ClaudeSDKClient` per conversation
- Friday-owned context

## Recommended approach

Friday-owned context.

## Reasoning

Input is visible and bounded, the tool set and options can change between requests, and working memory keeps its class and trust labels.

## Trade-offs

A process spawn per request (A6), and less benefit from prompt caching across turns.

## When to revisit

Decided in L4 from the A6 numbers. If spawn plus first token is over 1.5 s at p50, the warm client replaces this design: options become fixed per client, and context assembly moves to the client's session history with its own trust handling.

## Amendment (2026-12-15)

The decision above is unchanged. Owner decision of 2026-12-15 (P25): the warm-client fallback in "When to revisit" is limited so that a conversation can still change model between requests. If L4 measures over 1.5 s and adopts a warm client, all of these must hold, and if they cannot, the slower start is accepted:

1. Friday still writes every turn, summary, task-state row and label to SQLite, which stays the source of truth.
2. The warm client is a disposable cache. Closing it at any moment loses nothing.
3. A switch away from Claude closes the client. A switch back seeds a new one from SQLite alone, so turns answered by another model are included. A changed allowlist or prompt also rebuilds it, because its options are fixed.

This replaces "context assembly moves to the client's session history" above. The runtime contract takes one assembled prompt and never a session id ([ADR-025](ADR-025-provider-neutral-runtime-contract.md)).
