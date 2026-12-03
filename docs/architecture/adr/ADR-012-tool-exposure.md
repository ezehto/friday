# ADR-012 Tool exposure

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: DECIDED by the owner (D9); the trigger is a Design call.
- Design id: ADR-12

## Decision

Expose every tool of every enabled module on every request in the MVP, and measure the cost.

## Context

Tool schemas cost tokens on every request, but a selector adds code, misses and latency.

## Options

- All enabled tools
- A deterministic per-request selector with a `request_tools` re-run
- SDK tool search

## Recommended approach

All enabled tools, measured from L6. SDK tool search is turned off (`ENABLE_TOOL_SEARCH=false`) so the paid schemas stay visible.

## Reasoning

With four MVP modules the schema set is small, and a selector would be built for a cost nobody has measured.

## Trade-offs

Every request pays for every enabled schema, and the cost grows with each module.

## When to revisit

Exposed schemas exceed 2,500 tokens per request, or 20 percent of the typical request's input tokens. Then build the selector with `request_tools` and run the tool-search on and off benchmark against it.
