# ADR-015 Permission view

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: DECIDED by the owner (D14, D22).
- Design id: ADR-15

## Decision

PermissionRequest as a `command` hook (`friday-hook`) over a Unix socket to the companion with a nonce and an HMAC, answered only after the owner's confirm on the companion page. In the MVP the dashboard shows and denies only, with a 20 s hold. The allow path is designed and switched on after the MVP behind a setting, after its spike and a security review of the built code (L12).

## Context

Let the owner act on a session's permission requests from the dashboard without giving the model, voice, another web page or a process squatting a port any way to allow Bash.

## Options

- No view (terminal only)
- An `http` hook to the Friday port
- A human-only view over a socket with deny only
- The same with allow
- Standing grants

## Recommended approach

Socket transport, deny only in the MVP.

## Reasoning

An `http` hook lets any process that binds the port while Friday is down answer `allow` and collect secrets; the helper prints nothing unless a reply is authenticated, so the terminal stays the safe default; deny-only removes the worst outcome while rendering and race behaviour are proven.

## Trade-offs

The owner still allows in the terminal; a 20 s hold may delay the terminal dialog if it is suppressed during a hold (A13); the hook entries live in his global setup (D20).

## When to revisit

The allow spike and the security review pass (L12), or A13 fails (show only).
