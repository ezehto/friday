# ADR-018 Containerization and the host companion

- Status: Accepted (carried from the approved design, revision 8, 2026-11-20)
- Origin: DECIDED by the owner (D19, D25, D26, D27).
- Design id: ADR-18

## Decision

The MVP and every later release run in containers, as a split. The `friday` container holds the backend, the lean agent with the Claude Code CLI and SDK, the built dashboard, SQLite on a named volume and the local voice models. The `friday-host` companion on the host holds only what must touch the host (Claude Code sessions and runs, hooks, messaging, vault writes, `is-work`, git reads, the claude-mem proxy) and executes every host action after the owner's confirm on its own page. The lean agent uses the owner's subscription login through the mounted credentials file.

## Context

The owner wants containerized releases, but the bridge only means something if it reaches his real sessions, his terminal and his host files.

## Options

- Everything in containers with host state mounted in
- The split
- No containers

## Recommended approach

The split.

## Reasoning

With everything in a container, runs started inside it are not the owner's real sessions, he cannot attach to them from his terminal, and the sessions view, messaging and permission view lose their meaning. The split keeps the exposed part (browser, untrusted content, the model) in a non-root container and moves the privileged part into a small typed process whose confirm page is independent of the container.

## Trade-offs

Two processes to run and version; a second confirm page and login; the companion is privileged code that needs its own review; Unix-socket bind mounts and loopback access under Docker Desktop on WSL are unverified (A25); drvfs reads of the vault are slow, which is acceptable at its size; the container can read the owner's real subscription credential (accepted risk, D25).

## When to revisit

A25 fails (then TCP to the companion over `host.docker.internal` with the same HMAC and a pinned TLS certificate, or Docker Engine inside the distro); A29 fails (then the lean agent runs through the companion with the host login (D27), which brings isolation back to SDK options and env switches and grows the companion; then `claude setup-token`, declined for now); or the owner moves Friday to another machine.

## Note

The L3 plan records owner answers that refine this ADR without being in the design: no Node in the runtime image (P3), the D27 fallback also when the container does not see a host-side credential refresh (P4), and a dedicated socket directory if only a directory mount survives a companion restart (P5). The owner answered them on 2026-11-20; they are listed as Proposed changes marked "owner-answered, to be incorporated" until the owner ratifies them as part of this architecture.
