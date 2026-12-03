# ADR-021 Startup recovery of interrupted work

- Status: Proposed (new in the architecture set, 2026-12-02; not decided)
- Origin: Fills a gap: the design reconciles runs at startup but does not say what happens to an open trace or a proposal left `executing` by a crash. Listed as P10.
- Design id: none (new, ADR-21)

## Decision

At startup, before serving:

1. Close every trace without `ended_at` with trace status `error` and request outcome `failed`, with the reason `restarted` in its attributes.
2. For each container-only proposal in `executing`, call its tool's `verify` with the stored arguments. If verify can decide, set `executed` then `verified` (the write happened) or `failed` (it did not). If it cannot decide, set the new terminal status `unknown`. Never execute again.
3. Host-action proposals are not touched by the container. The companion owns their outcome: only the companion verifies its own `executing` rows in `host_proposals`, at its own startup, with the same rule. The container reads the status of a host-action proposal from the companion through a typed read operation (`proposal_status(id)`) and mirrors it.
4. Run the existing run reconcile.

Status `unknown` needs the owner: it is shown on the Approvals page with the action text and the reason, and it blocks a new proposal with the same `args_sha256` until the owner acknowledges it (an audited click). Each ToolSpec with `approval=required` declares `verify_can_decide` (true or false). `session_send` and `run_cancel` declare false, because a sent message or a stop cannot be confirmed from outside, so a crash during them always ends as `unknown`.

Transitions, explicit: `pending -> executing -> executed -> verified`, `executing -> failed`, `executed -> failed` (verify says the write is not there), `executing -> unknown` (startup only), plus `pending -> rejected` and `pending -> expired`. There is no direct `executing -> verified` jump.

## Context

Requests run in memory; proposals execute through a compare-and-set into `executing`. A crash between `executing` and `executed` leaves a row the design's transitions do not resolve. Write tools must never retry automatically (ADR-9).

## Options

- Leave such rows as they are and show them to the owner
- Re-execute them
- Verify them and record the result

## Recommended approach

Verify and record; never re-execute.

## Reasoning

Verify already exists for every approval-required tool and re-reads the target, so it usually tells whether the write happened; re-execution would break the at-most-once rule; leaving rows open hides state from the owner. Letting only the companion decide host actions keeps D26 intact: a compromised container cannot mark a host action done or failed.

## Trade-offs

A write that half-happened is reported as `failed` or `unknown` and needs the owner's attention; `unknown` is a new status beside the design's list; a new read operation on the companion; startup takes a little longer.

## When to revisit

A tool appears whose `verify` cannot decide and whose `unknown` outcome the owner finds too frequent.
