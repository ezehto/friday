# ADR-002 Backend framework

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-2

## Decision

FastAPI.

## Context

Streaming responses, two WebSockets, Pydantic schemas, one user.

## Options

- Django with Channels
- FastAPI
- Starlette alone

## Recommended approach

FastAPI.

## Reasoning

Native async and WebSockets, Pydantic models reused as tool schemas, no ORM or admin needed.

## Trade-offs

No built-in admin or auth, and less of the owner's Django experience reused.

## When to revisit

Multi-user, a need for an admin UI, or heavy relational data.
