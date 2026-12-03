# ADR-011 Conversation context ownership

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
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
