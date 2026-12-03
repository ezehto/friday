# ADR-014 Session interaction mechanism

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design; implements D13 and D15.
- Design id: ADR-14

## Decision

`ask` runs through the SDK with a strict read-only tool list, `task` runs through `claude --bg`; session state from `claude agents --json` plus `command` hooks over a Unix socket; messaging through the inbox socket with per-session opt-in; continue by fork when a session may be live.

## Context

Start, continue, watch and message the owner's sessions without relying on internal files or a listening port others could take over.

## Options

- `claude -p` for everything
- The SDK for everything
- `--bg` for everything
- `http` hooks to the Friday port
- Parsing transcripts
- Remote Control

## Recommended approach

The split above.

## Reasoning

`--bg` sessions outlive Friday and can be attached from a terminal; the SDK gives structured results and in-process denial for reads; `claude agents --json` is the documented outside view; a Unix socket in a 0700 directory cannot be squatted by a process binding a port; transcripts are internal and unstable; Remote Control has no third-party client API.

## Trade-offs

Usage of background runs may be unavailable (A17); replies can only be followed through status and hook events (A14); many interfaces are new and unverified, so L5 spikes them first.

## When to revisit

Claude Code documents an API for a session's output or a stable event stream, or a spike fails and its fallback becomes permanent.
