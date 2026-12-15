# Friday architecture

This folder is Friday's architecture: what the system is, how its parts talk, what is decided and what is only proposed. It replaces the design (`docs/specs/2026-11-20-friday-design.md`, revision 8) as the source of truth, by the owner's decision. The design stays in the repo as a historical input with the verbatim detail it was written with. Where this set and an implementation plan disagree, the plan is wrong until the owner decides otherwise; raise the mismatch, do not pick a side.

## Status

- Architecture set: merged to `main` on 2026-12-03 (PR #4, commit dea7da5) and the source of truth. P1 to P23, P32 and ADR-019 to ADR-024 are not decided; each stays Proposed until the owner answers it.
- Owner decisions on model providers, from the [model provider assessment](../specs/2026-12-15-friday-model-provider-assessment.md):
  - 2026-12-15: P24 to P27 are accepted and applied ([ADR-025](adr/ADR-025-provider-neutral-runtime-contract.md), [ADR-026](adr/ADR-026-role-to-model-resolver.md), dated amendments to ADR-001, ADR-009, ADR-010 and ADR-011, and the matching edits in this set).
  - 2026-12-16: spike A30 (a local model on this PC, P33) reported, and the owner accepted it as a pass on two conditions. It was not a clean pass: the first load after a server start took 44.0 s against a 30 s limit. Conditions: Friday preloads the model when the local-models stack starts, and L22 retests the first load after a server start. Full record: [spike A30 results](../guides/spike-a30-local-model-results.md).
  - 2026-12-16: P31 is confirmed, so layer L22 "Local models" is in the build order after L9 and before L10. P28 is accepted ([ADR-027](adr/ADR-027-native-ollama-runtime.md)) and **amends D1**: the Claude loop stays on the Claude Agent SDK and a local model uses Friday's own loop. P29 is accepted (an optional compose profile, with a dated note in ADR-018). P30 is accepted (the role picker and "Retry on local"); the picker still needs P9 (ADR-020), which is undecided, and the retry does not. All of this is planned L22 work and nothing is built.
  - P32 stays Proposed and optional.
  - Also decided: when Claude is unavailable, offer a one-click "retry on local" and never switch silently; no provider restriction by data class; Ollama support comes after L9; local models serve only Friday's own agents, and Claude Code handoffs always stay on Claude.
- Milestone U (L0 to L2, dashboard preview on mock data) is merged to `main`.
- Next: L3 backend foundation (plan in `docs/plans/2026-11-20-friday-l3-backend-foundation.md`). It waits for the owner's ratification of the answers he already gave in the L3 plan (P3, P4, P5) and for answers to the other Proposed changes below. Spikes A29 (a 24-hour credentials loop) and A25 (companion socket) have not run; they are on the L3 critical path and start first. A29's result is also an input to the L4 runtime contract (ADR-025).

## Reading order

1. [system.md](system.md): what Friday is, its components, boundaries and the high-level diagram.
2. [security.md](security.md): the approval model and the controls every other file relies on.
3. [agents.md](agents.md): the lean agent, subagents and handoffs to Claude Code.
4. [tasks-and-workflows.md](tasks-and-workflows.md): how a request runs, from message to outcome.
5. [memory-and-context.md](memory-and-context.md) and [integrations.md](integrations.md): sources and adapters.
6. [modules.md](modules.md), [data.md](data.md), [api.md](api.md): contracts.
7. [observability.md](observability.md), [deployment.md](deployment.md), [repository.md](repository.md), [technology.md](technology.md).
8. [mvp-and-future.md](mvp-and-future.md) and [implementation-checklist.md](implementation-checklist.md): what to build, in what order.
9. [adr/README.md](adr/README.md): the decision records.

## Labels used in this set

| Label | Meaning |
|---|---|
| D1 to D28 | owner decisions carried from the design (table below) |
| ADR-001 to ADR-018 | the design's ADR-1 to ADR-18, Accepted; ADR-019 to ADR-024 are Proposed; ADR-025 and ADR-026 are Accepted (2026-12-15) and ADR-027 is Accepted (2026-12-16) |
| P1, P2, ... | Proposed changes (below); the Status column says which are decided (P24 to P33 except P32) and which are not |
| A1 to A30 | assumptions and the layer that checks each ([implementation-checklist.md](implementation-checklist.md)) |
| S1 to S44 | acceptance scenarios; S-F and S-N ids are security findings |
| PR1 to PR11 | architecture principles in [system.md](system.md) (numbered P1 to P11 in the design; renamed so they are not confused with Proposed changes) |
| L0 to L22 | build layers; MVP is L0 to L11. L22 "Local models" (P31) is post-MVP by scope and is built after L9, before L10 |
| G1 to G8 | the design's goals ([definitions](#goals-journeys-and-tensions)) |
| J1 to J7 | the design's user journeys ([definitions](#goals-journeys-and-tensions)) |
| T1 to T3 | tensions between the owner's original scope and an owner decision ([definitions](#goals-journeys-and-tensions)) |
| request section N | a section of the 19-section architecture brief (2026-12-02), not stored in the repo |
| goal prompt section N | section N of `docs/specs/ai-goal-prompt.md`, the owner's original scope ([coverage](goal-coverage.md)) |
| verified (date), unverified, assumption | as in the design: checked, claimed but not checked, believed and not yet checked |

## Goals, journeys and tensions

Carried from the design (`docs/specs/2026-11-20-friday-design.md`). Goals and journeys come from design sections 3 and 6; tensions from "Tensions with the goal prompt" in its Requirements baseline. The journeys are short here; the design holds each in full.

| Id | Meaning | Source in the design |
|---|---|---|
| G1 | Answer the example requests from real sources and cite the source records | section 3 |
| G2 | Measure every lean request against the token budgets, and record the usage of full-setup runs where it is available | section 3 |
| G3 | Make adding a module a predictable, test-gated process that needs no core change | section 3 |
| G4 | Never execute a sensitive action unless the user approved its exact arguments | section 3 |
| G5 | Treat all external content as data; the model never produces markup | section 3 |
| G6 | Make every request inspectable after the fact | section 3 |
| G7 | Grow in layers, each demonstrated and reviewed before the next starts | section 3 |
| G8 | Keep documentation consistent: the MVP flags stale and superseded notes; from L13 a consistency check reports broken references and outdated notes, and fixes go through approved edits | section 3 |
| J1 | Morning focus (text, MVP): "What should I focus on today?" answered from work_state, hub Handoffs and the career plan | section 6 |
| J2 | Voice (MVP): push-to-talk request, local STT, the same path as text, one spoken sentence, nothing approvable by voice | section 6 |
| J3 | Capture with approval (MVP): a decision note drafted as a proposal and written only after the owner's confirm on the companion page | section 6 |
| J4 | Last week (delegation, MVP): the main agent delegates the read to the `work-historian` subagent and shows a timeline | section 6 |
| J5 | Inspect a request (MVP): in Traces, the decision, tools, tokens, cost and latency of the last request | section 6 |
| J6 | Handoff (MVP): a code review or task handed to Claude Code with the owner's full setup, after his confirm | section 6 |
| J7 | A live session's permission request (MVP): shown in the Permissions view; deny there, allow in the terminal | section 6 |
| T1 | Provider coupling (goal prompt section 13): the owner asked for no tight coupling to one provider; D1 and D12 chose the Claude Agent SDK and Claude Code. The loop sits behind `AgentRuntime`, so a second provider costs a new runtime, retuned prompts and an eval rerun. The neutral contract is decided (ADR-025), and so is a second runtime for local models (ADR-027, L22, planned) | Requirements baseline, "Tensions" |
| T2 | MVP size (goal prompt sections 20 and 28): the owner asked for the smallest useful MVP; D12 to D15 enlarged it. Milestones U and A are the smallest useful system, and milestone B completes the MVP | Requirements baseline, "Tensions" |
| T3 | Career roadmap source (goal prompt section 5): the scope put the roadmap in the second brain or a career module; D6 makes the career-roadmap repo the source of truth, read only, with vault career notes as a second source | Requirements baseline, "Tensions" |

## Coverage of the original scope

[goal-coverage.md](goal-coverage.md) maps each of the 28 sections of the owner's original scope (`docs/specs/ai-goal-prompt.md`) to where this set answers it, and marks each as Aligned, Aligned with change or Deferred.

## Coverage of the requested sections

| # | Requested section | File and heading |
|---|---|---|
| 1 | System architecture | [system.md](system.md), "1. System architecture" |
| 2 | Core components | [system.md](system.md), "2. Core components" |
| 3 | Agent architecture | [agents.md](agents.md) (request steps, "Direct versus delegate versus hand off", "Candidate specialist agents") |
| 4 | Module architecture | [modules.md](modules.md), "Manifest contract", "Module cards" |
| 5 | Memory and context | [memory-and-context.md](memory-and-context.md), "Where each kind of information belongs" |
| 6 | Task and workflow execution | [tasks-and-workflows.md](tasks-and-workflows.md), "Lifecycle", "Task types", "Persistence and resume" |
| 7 | External integrations | [integrations.md](integrations.md), "Adapter approach", "Integration cards" |
| 8 | Data architecture | [data.md](data.md), "Initial schema proposal" |
| 9 | API and communication | [api.md](api.md), "Service-to-service authentication" |
| 10 | Security | [security.md](security.md), "Approval model" |
| 11 | Observability and reliability | [observability.md](observability.md) |
| 12 | Deployment | [deployment.md](deployment.md) |
| 13 | Repository structure | [repository.md](repository.md) |
| 14 | Technology decisions | [technology.md](technology.md) |
| 15 | MVP versus post-MVP versus future | [mvp-and-future.md](mvp-and-future.md), "Decide now (hard to change) versus safe to defer" |
| 16 | ADR list | [adr/README.md](adr/README.md) and the ADR files |
| 17 | Diagrams | the table below |
| 18 | Documentation structure | this file, "Documentation structure" |
| 19 | Implementation checklist | [implementation-checklist.md](implementation-checklist.md) |

## Diagrams

| Diagram | File and heading |
|---|---|
| High-level system | [system.md](system.md), "High-level diagram" |
| Agent and orchestrator | [agents.md](agents.md), "Diagram: orchestrator and agents" |
| Module and plugin | [modules.md](modules.md), "Diagram: module and plugin structure" |
| Request and task execution flow (three sequence diagrams: request, container-only approval, host-action approval) | [tasks-and-workflows.md](tasks-and-workflows.md), "Diagram: request and task execution flow" |
| Memory and context flow | [memory-and-context.md](memory-and-context.md), "Diagram: memory and context flow" |
| External integrations | [integrations.md](integrations.md), "Diagram: external integrations" |
| Deployment | [deployment.md](deployment.md), "Diagram: deployment" |
| Extra: data entities | [data.md](data.md), "Core entities and relationships" |
| Extra: interfaces | [api.md](api.md), "Diagram: interfaces" |
| Extra: layer dependencies | [implementation-checklist.md](implementation-checklist.md), "Dependencies between components" |

## Decision map (D1 to D28)

Every owner decision of the design, with its meaning carried unchanged and the files that apply it.

| Id | Decision | Applied in |
|---|---|---|
| D1 | Runtime: a Friday-owned core with the loop on the Claude Agent SDK for Python, subscription login, in-process tools, an API key as the exit path. **Amended 2026-12-16 (P28, ADR-027):** the Claude loop stays on the Claude Agent SDK; a local model, if used, runs on Friday's own loop | [agents.md](agents.md), [technology.md](technology.md), ADR-001, ADR-027 |
| D2 | Claude Code is one worker Friday calls for coding; claude-mem, the vault and Claude Code are siblings under Friday, not layers of a stack (the coding-worker part is superseded by D12) | [system.md](system.md), [integrations.md](integrations.md) |
| D3 | Hosting: this PC only, bound to localhost, single user | [system.md](system.md), [deployment.md](deployment.md), [security.md](security.md) |
| D4 | Work data: work Jira (post-MVP, L14) and, from L7, the vault's Work notes and work-project claude-mem records; work email and work calendar stay out entirely; work sources sit behind one module setting that disables them, default on | [memory-and-context.md](memory-and-context.md), [security.md](security.md), [integrations.md](integrations.md) |
| D5 | Voice in the MVP: push-to-talk in the dashboard, a short spoken reply, detail on the board | [system.md](system.md), ADR-008 |
| D6 | Friday is its own git repo; the career plan is a separate project Friday only reads | [repository.md](repository.md), [modules.md](modules.md) |
| D7 | Vault writes go through `vault_git.py write-note`, only after dashboard approval, new notes only in the MVP; missing script features are added in the vault tooling's own repository (see P14 for the wording) | [integrations.md](integrations.md), [tasks-and-workflows.md](tasks-and-workflows.md), ADR-006 |
| D8 | The GitHub repo is public; every fixture is synthetic; tests that need the real vault or the owner's skills run only locally (`make contract`), never in CI | [security.md](security.md), [repository.md](repository.md), [observability.md](observability.md) |
| D9 | MVP trim: claude-mem writes, conflict detection, the tool-search benchmark, the samples-freshness CI gate and the per-request tool selector move to the layer that first needs them; all enabled tools are exposed and the cost measured; settings never loosen approval, so there is no automatic approval of any kind | [tasks-and-workflows.md](tasks-and-workflows.md), [mvp-and-future.md](mvp-and-future.md), ADR-012 |
| D10 | Voice is free and local only: Moonshine v2 streaming STT and Kokoro TTS (Piper as the lighter option) on CPU, behind the same three protocols, no paid voice key | [system.md](system.md), [technology.md](technology.md), ADR-008 |
| D11 | Because work data is in the MVP: the data class label on every retrieved item and on working memory, the refusal to write work-class content into a Personal vault folder, and per-class trace retention | [security.md](security.md), [memory-and-context.md](memory-and-context.md), [data.md](data.md) |
| D12 | Hybrid runtime: the lean, isolated agent stays for quick requests and voice; development, code review, documents and anything needing the owner's skills and agents is handed to Claude Code with his full setup (vault commands excluded); the bridge is in the MVP | [agents.md](agents.md), [system.md](system.md), ADR-013 |
| D13 | Friday interacts with the owner's Claude Code sessions: (a) see them, (b) start a session or continue a past one with a new instruction and report the result, (c) send an instruction to a live session and see its reply, (d) show a session's permission request and allow or deny it | [integrations.md](integrations.md), ADR-014 |
| D14 | The permission view in the MVP shows and denies only; allowing stays in the terminal; the allow path is switched on after the MVP (L12), behind a setting, after its spike and a security review of the built code | [security.md](security.md), [integrations.md](integrations.md), ADR-015 |
| D15 | Live-session messaging stays in the MVP with its safeguards; if the wire-format spike fails, the fallback is continue by fork | [integrations.md](integrations.md), ADR-014 |
| D16 | After an approved vault write Friday runs `vault_git.py index`; commits happen only in the owner's end-of-day command | [integrations.md](integrations.md), [memory-and-context.md](memory-and-context.md) |
| D17 | Trace payload retention: 7 days for work-class, 30 days for personal; metadata is kept | [data.md](data.md), [security.md](security.md) |
| D18 | Visual direction: a HUD-style layout (dark canvas, faint grid, a central circular core showing agent state, framed panels in left and right columns, a top status bar) in a warm near-black palette with saturated orange primary and muted teal-green secondary accents, white text; reference images not stored in the repo; the interface is an original design | [system.md](system.md), [technology.md](technology.md) |
| D19 | The MVP and every later release run in containers, split into the `friday` container and the `friday-host` companion; one compose file; versioned images; ports on 127.0.0.1 only; non-root containers; no secret baked into an image | [deployment.md](deployment.md), [system.md](system.md), ADR-018 |
| D20 | Hook entries go in the owner's global Claude Code settings, beside his existing hooks; he applies them himself from `friday-host hooks print` after a dated backup; Friday never writes that file | [integrations.md](integrations.md), [deployment.md](deployment.md) |
| D21 | No Claude Code sandbox read-deny for Friday's folders (the owner declined it); no control relies on such a rule | [security.md](security.md), [integrations.md](integrations.md) |
| D22 | The 20 s permission hold and the 60 min background-run timeout stay until the spikes report | [tasks-and-workflows.md](tasks-and-workflows.md), [observability.md](observability.md) |
| D23 | Approved by the owner: dark theme only in the MVP; every handoff needs his confirm; the accepted risks (subscription terms gray area, work material under a personal subscription, live-session messaging in the MVP) | [security.md](security.md), [agents.md](agents.md), [mvp-and-future.md](mvp-and-future.md) |
| D24 | Live-session messaging is built in the MVP behind a module setting that is off by default and stays off until a security review of the built code passes | [integrations.md](integrations.md), [security.md](security.md) |
| D25 | The lean agent uses the owner's existing subscription login by mounting only his credentials file, never his whole Claude Code directory (he declined `claude setup-token`); mechanics spiked first in L3 (A29); accepted owner risk: the container can read the real credential | [deployment.md](deployment.md), [security.md](security.md) |
| D26 | Host actions are confirmed on the companion's own page (`127.0.0.1:8741`), with its own login and a second window | [security.md](security.md), [tasks-and-workflows.md](tasks-and-workflows.md) |
| D27 | If the A29 spike shows token refresh needs write access to the credentials file, the lean agent runs through the companion with the host login; the file is never mounted read-write | [deployment.md](deployment.md), ADR-018, ADR-025 |
| D28 | Development puts the dashboard UI first, with mocked data, so the owner can see the expected output before the backend exists (Milestone U); that the preview is the real frontend built against the shared schema is a Design call pending the owner's objection (design Q1) | [mvp-and-future.md](mvp-and-future.md), [repository.md](repository.md) |

## Proposed changes

P1 to P23 and P32 are not decided and not applied anywhere in this set; each needs the owner's answer. P24 to P27 were accepted and applied on 2026-12-15. P28 to P31 were accepted on 2026-12-16 after spike A30 (P33), and their changes are planned L22 work, not built. The Status column shows each. P24 to P33 come from the [model provider assessment](../specs/2026-12-15-friday-model-provider-assessment.md), section 11.

| Id | Status | What | Why | Impact | Affected decisions and documents | Layer / L3 plan task affected |
|---|---|---|---|---|---|---|
| P1 | Proposed | Keep ADRs in `docs/architecture/adr/ADR-NNN-<slug>.md` instead of `docs/adr/NNNN-<slug>.md` | the owner asked for this layout; the design (section 26) and the L3 plan (Task 17) name `docs/adr/` | the L3 plan's Task 17 and its acceptance line "`ls docs/adr` shows 18 files" change | design section 26; L3 plan | L3 Task 17 |
| P2 | Proposed | Point the README, the plans and future plans at this set instead of the design ("Spec N" references) | the set replaces the design as source of truth | doc edits outside this folder; plans cite set files and ADR ids | L3 plan, Milestone U plan, README | L3 Task 17; docs outside this folder |
| P3 | Proposed | No Node runtime in the backend image: the pinned native Claude Code binary, checksum-verified, with the SDK's `cli_path` pointing at it | owner-answered 2026-11-20, to be incorporated: the L3 plan records the owner's answer (Q1), while the design still plans Node 22 in the runtime stage | Dockerfile stages; one CLI version for the SDK and `auth status` | ADR-018; the design's image description | L3 Spike A29, Task 15 |
| P4 | Proposed | Apply the D27 fallback also when the container does not see a host-side credential refresh (single-file bind keeps the old inode) | owner-answered 2026-11-20, to be incorporated: L3 plan owner answer (Q2); D27 names only "refresh needs write access" | broadens when the lean agent moves to the host; depends on the lean-runner requirements in P23 | D25, D27, A29, ADR-018, P23 | L3 Spike A29, Task 12; L4 |
| P5 | Proposed | If only a directory mount survives a companion restart, put `host.sock` in a dedicated `channel/` directory that holds only that socket | owner-answered 2026-11-20, to be incorporated: L3 plan owner answer (Q3); the design names a single-file socket mount | companion paths and the compose mount | A25, ADR-018 | L3 Spike A25, Tasks 9, 15 |
| P6 | Proposed | Correct ADR-003's reason ("Docker is unavailable in WSL (verified)") to "zero extra services; one process" | it contradicts D19 and the verified Docker facts; the L3 plan already plans this correction | wording only; the decision is unchanged | ADR-003, D19 | L3 Task 17 |
| P7 | Proposed | Leave Docker out of the MVP exclusions list in [mvp-and-future.md](mvp-and-future.md) | an earlier exclusions list named Docker, which contradicts D19; the design is historical and is not edited | wording in this set only | D19, mvp-and-future.md | none (this set only) |
| P8 | Proposed | Adopt ADR-019 backup and recovery | the design has no backup or restore; audit and proposals would be lost with the volume | new `make backup`, `friday-host backup`, pre-migration copies, a runbook step; backups capped at 7 days | D17, ADR-003, S-N2 | L3 Task 4 (pre-migration copy); L3 Task 15 (Makefile) |
| P9 | Proposed | Adopt ADR-020 owner preferences | the owner's request asks where preferences live; the design names none | a `core` row in `module_settings`; one settings route in L8 | D9, design sections 12, 15 | L8 |
| P10 | Proposed | Adopt ADR-021 startup recovery | the design does not resolve open traces or proposals left `executing` after a crash | a startup step before serving; verify, never re-execute | ADR-009, ADR-016 | L6 (proposals); L4 (traces) |
| P11 | Proposed | Adopt ADR-022 operational schema | the owner asked for an initial schema; several tables have no columns in the design | plans for L6 to L10 start from the proposed columns | D11, D17, ADR-003 | L6 to L18, per table |
| P12 | Proposed | Adopt ADR-023 release versioning and rollback | D19 says images are versioned per release, but no procedure exists | git tags, image tags, backup-based rollback, forward-only migrations | D19 | L3 Task 15 (image tags); first release |
| P13 | Proposed | Put the runbook at `docs/guides/runbook.md` (with the style guide already in `docs/guides/`) | the design and the L3 plan name `docs/runbook.md`, while the repo keeps build documents in `docs/guides/` | L3 plan Tasks 1 and 17; links from the README | design section 26; L3 plan | L3 Tasks 1, 17 |
| P14 | Proposed | Restate D7 as "only after the owner's confirm on the companion page" | D7 says "after dashboard approval"; D26 moved every host action, including vault writes, to the companion page, which the design already applies in its write path | wording of D7 only | D7, D26, ADR-006 | none (wording) |
| P15 | Proposed | Adopt ADR-024 container log rotation | logs grow without bound on a long-running local stack | `compose.yaml` logging options in L3 | D19 | L3 Task 15 (compose and `compose_lint`) |
| P16 | Proposed | Adopt the L3 plan's stricter `/data` check: an allowlist of filesystem types (`ext4`, `xfs`, `btrfs`, adjusted by the A25 record) instead of refusing only 9p and drvfs | the L3 plan makes this Design call; the design states the narrower rule | startup refuses unknown filesystem types too | A5, design section 27 | L3 Task 3 |
| P17 | Proposed | Settle the CLI's "read-only" wording: the CLI has `traces purge` and `conversations purge`. Either move both purges to a CSRF-protected browser route, or define read-only as "no approve-capable action" and list purge as the one exception | the design calls the CLI read-only (S-N2) and also gives it purge commands; the decided text is kept as the design had it | the CLI socket's allowed operations, or a new route and button | S-N2, D17, security.md, data.md | L3 Task 14; L4 (retention) |
| P18 | Proposed | The companion enforces the messaging gate (D24) and the allow-path gate itself, from a 0600 config file only the owner edits, with an audit row per change | a container setting alone could open a host-side gate if the container is compromised | a companion config file and check; the container setting becomes a display of it | D24, D14, security.md | L10; L12 |
| P19 | Proposed | Audit every `module_settings` change with the hashes of the old and the new value | settings changes (work sources, messaging) change what Friday may do | one audit row per change | D11, D24, data.md | L6 |
| P20 | Proposed | Carry `contains_run_result` with the trust label on summaries and turns; the no-handoff rule applies whenever a flagged row is in context | a run result summarised into memory would otherwise escape the one-request rule | two columns; a context-assembly check | D23, data.md, memory-and-context.md | L4 (migration 0002); L10 |
| P21 | Proposed | Execute operations take only `{proposal_id}` and run the companion's stored arguments, triggered by the confirm-page POST with a compare-and-set that checks expiry | makes the operation signature match the rule that the companion runs only what it showed | companion operation signatures | D26, ADR-009, api.md | L6; L7; L10 |
| P22 | Proposed | Bind the hash of the request bytes into the hook hello MAC (optional, low) | ties the first hook message to its content | helper and companion hello format | ADR-015, api.md | L10 |
| P23 | Proposed | Requirements for the D27 fallback: a separate lean-runner process with its own config directory, no access to companion secrets, database or sockets, a separate uid preferred, A11 checks re-run on the host | the design notes the fallback grows the companion but sets no isolation for it | a host process and its checks, if the fallback is taken | D27, A11, security.md | L3 Spike A29 result; L4 |
| P24 | Accepted 2026-12-15 | Adopt ADR-025: a provider-neutral `AgentRuntime` contract, with the execution wrapper as the authoritative tool gate | the SDK gates do not exist on another runtime, and `can_use_tool` does not see allowed tools | contract shape and failure kinds in L4; `CLAUDE_CODE_MAX_RETRIES` replaces the "one retry after 2 s" rule; S10 and the "three gates" wording change; useful even if no Ollama runtime is built | ADR-001, ADR-009, PR2, T1, D27, P23, agents.md, tasks-and-workflows.md, observability.md, security.md, modules.md | L4, L6; takes the Spike A29 result as input |
| P25 | Accepted 2026-12-15 | Constrain the A6 fallback: SQLite stays the source of truth and a warm client is a disposable cache (assessment section 6.5) | the current fallback would tie a conversation to Claude | may rule out a warm client; a slower start is then accepted | ADR-011, A6, agents.md | L4, before A6 is decided |
| P26 | Accepted 2026-12-15 | Adopt ADR-026: role-to-model resolver, `provider:model` format, one snapshot per request; ADR-010's bar applies to any model pair | roles must be switchable without touching running work | settings format only; no default changes | ADR-010, system.md | L4 |
| P27 | Accepted 2026-12-15 | Store the full `provider:model` value in `traces.model`; allow null cost and cache figures | traces could not tell providers apart, and a zero cost would mislead | no new column; trace view schema | data.md, observability.md, `frontend/src/mocks/mock.schema.json` | L4, L8; L3 plan Tasks 5 and 12 (`Usage` and the startup check record null for a missing count; a value with no colon means Claude) |
| P28 | Accepted 2026-12-16 | Adopt ADR-027: a native Ollama runtime with a Friday-owned loop. **Amends D1**, which puts the loop on the Claude Agent SDK; Claude stays on it. D1 is amended in the decision map (2026-12-16) | local inference without the Claude CLI | one runtime, one context profile, a `providers` health list | D1, PR1, ADR-001, integrations.md, system.md, api.md, goal-coverage.md row 13 | L22 |
| P29 | Accepted 2026-12-16 | Run Ollama as an optional compose profile: GPU, non-root, no published port, internal network, cloud features off (a note in ADR-018) | keeps D19 and leaves Claude-only use unchanged | one optional service, one volume, one pull target | D19 (non-root is required; a failure goes back to the owner), ADR-018, deployment.md, technology.md | L22 |
| P30 | Accepted 2026-12-16; the picker needs P9, undecided | Add the role picker and the owner-clicked "Retry on local" with the chain rules in assessment section 6.7. **The picker requires P9 (ADR-020)**; the retry does not | switching without disruption or silent fallback, and no duplicate work | one settings row, two routes, a `retry_of` column, failure fields in frames | P9, P19, ADR-009, ADR-020, S-N9, api.md, `schema/frames/` | L22; needs P24, P26, P28, P29 |
| P31 | Accepted 2026-12-15 on condition; confirmed 2026-12-16 | Add layer L22 "Local models", after L9 and before L10. It is a post-MVP layer by scope, scheduled between Milestones A and B; neither milestone's acceptance depends on it | the owner set the timing | delays L10; an exception in "What can wait", which forbids building later layers early | mvp-and-future.md, implementation-checklist.md, index.md labels | L22 |
| P32 | Proposed; optional | Hardening: refuse `ANTHROPIC_BASE_URL` in `compose_lint` and at `ClaudeSdkRuntime` startup | setting it alone sends the owner's login to another endpoint | one lint rule, one check, two tests | D25, D27, security.md | L3 Task 15 or L4 |
| P33 | Approved 2026-12-15; reported 2026-12-16, accepted as a pass on two conditions | Add spike A30 (phase 0) with its pass values and its default | local usefulness on this GPU is unproven | no repo code | D19, implementation-checklist.md assumptions | done; see [the A30 record](../guides/spike-a30-local-model-results.md) |

Requested topics that the design decided otherwise, with no change proposed: multi-user authentication and roles, remote access, cloud or production hosting and horizontal scaling are non-goals (single user on localhost, D3, principle PR10); email, Jira and calendar agents stay post-MVP module tools (L14, L16, L17); job queues and brokers stay out until L19 (ADR-016, ADR-017); CI/CD stays CI only, with local deployment by the owner. Changing any of these would need a new owner decision.

## Documentation structure

| Path | Purpose | Kept current by |
|---|---|---|
| `docs/architecture/index.md` | this guide: status, reading order, coverage, decision map, Proposed changes | every change to the set |
| `docs/architecture/goal-coverage.md` | coverage of the owner's original scope, section by section | every change that moves a decision the scope names |
| `docs/architecture/*.md` | one file per architecture topic (the coverage table) | the layer that changes the topic |
| `docs/architecture/adr/` | ADR files and their index | a new ADR per significant decision; status changes only by the owner |
| `docs/specs/` | the design (historical input) and the owner's original scope | not edited for new decisions |
| `docs/plans/` | one implementation plan per milestone or layer, written against this set | each plan before its layer starts |
| `docs/guides/` | documents the build creates: style guide, runbook, spike results | each layer's "docs updated" step |
| `docs/handoff/` | onboarding notes for the next working session | each session |
| `README.md` | developer entry point | each milestone |

Rules for the set: no em dashes or en dashes; synthetic examples only (public repo, D8); decision ids cited where a decision is used; a conflict is flagged as a Proposed change, never applied silently; a deferral names its trigger.
