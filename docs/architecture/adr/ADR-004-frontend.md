# ADR-004 Frontend

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design; built in Milestone U.
- Design id: ADR-4

## Decision

React with TypeScript and a Vite SPA, plain SVG charts, npm.

## Context

A block-based dashboard, the first frontend in the owner's workspace.

## Options

- Next.js
- Vite SPA
- Server-rendered HTMX

## Recommended approach

Vite SPA.

## Reasoning

No SSR need, typed blocks, a large ecosystem for the portfolio. HTMX was considered: smaller, but the board's live updates over WebSocket and typed block components fit React better.

## Trade-offs

A second toolchain to learn, and `node_modules` on the Windows drive is slow (kept in a named volume).

## When to revisit

If the block set stays tiny and React's cost shows up, HTMX becomes the cheaper option.
