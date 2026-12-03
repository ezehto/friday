# ADR-024 Container log rotation

- Status: Proposed (new in the architecture set, 2026-12-02; not decided)
- Origin: Fills a gap: the design sends JSON logs to stdout but sets no rotation. Listed as P15.
- Design id: none (new, ADR-24)

## Decision

Set Docker's `json-file` log driver options on the `friday` and `preview` services to a size cap with a small number of rotated files (values set and verified in L3), and check them in `compose_lint`. The companion logs to a file in its state directory with the same kind of cap (size-based rotation, a few files) and drops files older than 7 days. Subprocess stderr (`claude`, `git`, the vault script) passes the redactor before it reaches any log, and a test feeds a fake token through stderr and checks it is not in the log.

## Context

Logs carry `trace_id` (from L4) and never content, secrets, tokens or hook bodies, but they grow without bound on a long-running local stack. Subprocess stderr is the one log input Friday does not write itself.

## Options

- Docker defaults
- Driver options per service in `compose.yaml`
- A log shipper

## Recommended approach

Driver options per service.

## Reasoning

One compose setting, no new service; traces, not logs, hold the detail.

## Trade-offs

Old log lines are dropped; option names and defaults under Docker Desktop are unverified until L3; the stderr redaction relies on the redactor's patterns.

## When to revisit

A log shipper or OTLP export is added (section 23 trigger).
