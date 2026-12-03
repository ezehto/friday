# ADR-005 Module mechanism

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: Design call, adopted with the design.
- Design id: ADR-5

## Decision

In-repo modules with typed manifests feeding one static capability and tool registry.

## Context

Adding new modules (finance, health and others) without rebuilding the core.

## Options

- Plugin architecture with entry points and dynamic loading
- Capability registry
- Tool registry only

## Recommended approach

Manifests feeding a combined registry, with a static module list.

## Reasoning

Every module needs capabilities (cost grouping), tools (execution), widgets and approvals in one place. Dynamic loading buys nothing when all code is in the owner's own repo.

## Trade-offs

Adding a module is a code change and a release (one line in `MODULES`).

## When to revisit

Modules live in other repos or come from other people.
