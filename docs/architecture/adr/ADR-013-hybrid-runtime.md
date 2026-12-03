# ADR-013 Hybrid runtime

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: DECIDED by the owner (D12); one-click proposals for every handoff adopted in design revision 4 and confirmed by D23.
- Design id: ADR-13

## Decision

A lean agent for quick requests and voice, plus a bridge that hands work needing the owner's workflow to Claude Code with his full setup, through one-click proposals.

## Context

Development, reviews and documents depend on the owner's skills, agents, hooks and plugins, while quick questions and voice need low cost and a small, safe tool set.

## Options

- Lean agent only (rebuild the workflow inside Friday)
- Full Claude Code for everything (approach A)
- Hybrid

## Recommended approach

Hybrid.

## Reasoning

No second copy of the owner's workflow, measured and isolated cost for the frequent requests, and Claude Code stays the place where development happens. Vault commands are not handed off: the end-of-day command commits the vault and the vault is not an allowed repo.

## Trade-offs

Two runtime modes to test and explain; full-setup runs are heavy and draw on the same plan limits; headless runs execute project hooks and `.mcp.json` without a trust dialog, so the allowlist and the trust-file check matter; every handoff costs the owner a click.

## When to revisit

Full-setup runs become cheap enough to serve quick requests, or the lean agent grows tools that duplicate the owner's skills.
