# MVP, post-MVP and future

Covers request section 15. The MVP is layers L0 to L11 in three milestones. The design calls the MVP larger than the smallest useful system because owner decisions D12 to D15 added the bridge, sessions, messaging and the permission view; milestones U and A are the smallest useful system, and milestone B completes the MVP the owner asked for (tension T2).

## What the MVP proves

The owner talks to Friday by text or push-to-talk; Friday understands, retrieves the relevant vault and claude-mem context (Personal and Work) in layers, uses tools, delegates once where it pays off, hands work that needs the owner's workflow to Claude Code with his full setup after his confirm, shows his sessions, messages the ones he opts in (once the messaging gate opens) and lets him deny their permission requests, produces structured widgets on a board, keeps context across turns, asks approval before writing, keeps work content out of Personal notes, runs in containers with a host companion, and makes every request inspectable with its token cost.

## Milestones and layers

| Milestone | Layers | Done when | Status |
|---|---|---|---|
| U, dashboard preview (D28) | L0 preview foundation; L1 visual design, block renderer and core; L2 preview views and scenarios | S42 to S44 pass and the owner has judged the preview | merged to `main` |
| A, first usable | L3 backend foundation; L4 lean core loop; L5 bridge spikes; L6 registry and approvals; L7 knowledge; L8 dashboard wiring; L9 local modules with the subagent | S1 to S11, S13 to S17, S35 to S39 and S41 pass (S6 live in 5 of 5 runs), the eval set passes, and the owner has used Friday for a week of mornings (J1) | next: L3, waiting for answers to the Proposed changes |
| B, MVP complete | L10 Claude Code bridge; L11 push-to-talk voice | S12, S18 to S34 and S40 pass (S22 in `make contract`, S23 live in 5 of 5 runs), the routing category of the eval set passes, the typical lean request stays under 12,000 input tokens above baseline | planned |

One layer at a time. Each layer ends with tests green in CI, a demonstration, docs updated and a review before the next starts.

## In the MVP

| Area | Content |
|---|---|
| Runtime | the `friday` container and the `friday-host` companion (D19); the lean agent (D1, D25); the bridge (D12, D13) |
| Modules | knowledge (vault and claude-mem reads with class labels, new-note proposals); projects (hubs, work_state, git, `work-historian`, a standup from git and claude-mem, risks and milestones where hubs have them); career (read-only, including "What should I learn next?"); daily_focus (read-only); claude_code (runs, sessions view, messaging behind its gate, permission view with deny) |
| Widgets | stat, chart, table, task_list, progress, daily_focus, project_status, career_progress, work_timeline, learning_roadmap, standup, claude_run, task_queue, alert (plus the general `facts`, `note`, `list`, `timeline`) |
| Views | board, conversation drawer, approvals, traces, modules, sessions, permissions, style guide, plus the companion's confirm page |
| Safety | data-class labels, the work-to-Personal write and handoff refusals, the work-sources setting, per-class retention (D11, D17) |
| Voice | local push-to-talk (D5, D10) |
| Theme | dark only (D18, D23) |

## Post-MVP layers

| Layer | Goal | Depends on |
|---|---|---|
| L12 Permission allow path | allow a waiting request from the dashboard, behind a setting, after its spike and a security review of the built code (D14) | L10 |
| L13 Knowledge write-back | claude-mem outcome saves, vault and claude-mem conflict detection, edits to existing notes with a diff, the consistency check (G8), the link index | L7 |
| L14 Jira and task management | "What Jira tickets need my attention?", the standup with Jira, Jira pack widgets, the `kanban` and `person` blocks, live widgets (S-N10), the samples-freshness CI gate | L9, A10 |
| L15 Code hosts | pull request and CI status for project cards | L9 |
| L16 Calendar | "Plan my week", calendar items in daily focus | L9 |
| L17 Email | "Summarize my important emails", read-only | L9, L16 |
| L18 Research | read the public web away from private data | L6 |
| L19 Automation | morning brief, weekly review, scheduled read-only checks, reminders; the workflow engine of ADR-17 | ADR-17's trigger, L13 |
| L20 Board extensions | custom widget, tap-to-ask, `interview_prep`, phone layout, opt-in browser notifications | L8 |
| L21 Conversational voice | barge-in and VAD with Pipecat in the same process | L11 |
| L22 Local models | `OllamaRuntime` (ADR-027), `ollama` compose profile, role picker, Retry on local; scheduled after L9 and before L10 | L9, the L4 contract, the L6 gate; the picker also needs P9 |

Post-MVP layers are numbered in a suggested order; the "Depends on" column holds the real technical dependencies.

L22 "Local models" (P31, confirmed by the owner on 2026-12-16 after spike A30): a native local-model runtime (ADR-027), its optional compose profile, the role picker and "Retry on local". It is post-MVP by scope but is built after L9 and before L10, so it sits between Milestones A and B and neither milestone's acceptance depends on it. It is planned work, not built. Its closing step is the phase 4 eval (the 20-prompt set per role on both providers, with a check of the values in structured output), and no default changes before it. Its two A30 conditions are in [implementation-checklist.md](implementation-checklist.md).

## Mapping to the goal prompt's suggested layers

The goal prompt (section 19, `docs/specs/ai-goal-prompt.md`) suggests fourteen layers, 0 to 13, and asks for a better order if one exists. Source: the design's section 29 and [index.md](index.md) (D9, D12, D28). The order and some boundaries changed; no suggested layer was dropped.

| Goal prompt layer | Friday layer | Split, merged or reordered |
|---|---|---|
| 0 Project foundation and architecture | L0 (repo, frontend), L3 (backend) | split: the frontend foundation comes first (D28), the backend foundation adds the container image, the companion skeleton and the trace store |
| 1 Friday core agent and orchestrator | L4 | adds the event bus, token and latency tracing, retention and trust labels on working memory |
| 2 Tool registry and integration framework | L6 | later than suggested: the bridge spikes (L5) come first; gains the approval gate so the first write (L7) already uses it |
| 3 Second brain and claude-mem integration | L7 | same content; writes are proposals executed by the companion |
| 4 Basic dashboard | L0 to L2 (preview), L8 (wiring) | reordered: built first on mock data in the real schema (D28), and merged with layer 5 |
| 5 Controlled visual widget and block system | L1 (renderer, HUD, core), L8 (server validator and recipes) | merged with layer 4 in the preview; the schema contract comes first (L0) |
| 6 Jira and task management | split: tasks L9, Jira L14 | task state is a local source (claude-mem work_state) and ships with the projects module; Jira is external and work-scoped |
| 7 Calendar and daily planning | split: daily focus L9, calendar L16 | daily focus works from local sources; the calendar adds a provider and approvals |
| 8 Email | L17 | later; personal only, read-only first |
| 9 Subagent delegation | L9 | earlier than suggested: one narrow subagent, because the MVP must prove delegation |
| 10 Voice interface | L11 push-to-talk, L21 conversation | split: push-to-talk is in the MVP (D5); conversation waits for Pipecat |
| 11 Coding and development assistant | L5 spikes, L10 bridge | replaced by the Claude Code bridge (D12, D13), which uses the owner's own coding setup |
| 12 Career and self-improvement module | L9 | earlier than suggested: it reads only local sources and needs no integration |
| 13 Advanced automation | L19 | later: it needs the event bus, a workflow engine (ADR-017), knowledge write-back and trust in the approval model |

Friday layers with no counterpart in the goal prompt: L12 permission allow path (D14), L13 knowledge write-back, L15 code hosts, L18 research, L20 board extensions.

## Future (no layer yet)

Finance, health and fitness, home automation, news monitoring, document analysis, personal analytics, additional communication platforms, additional project-management systems, additional development tools, custom AI agents, reminders, personal knowledge management beyond L13 ([integrations.md](integrations.md) lists the extension point of each). Also: standing permission grants only with a new ADR; a reply view if Claude Code documents one; the per-request tool selector when ADR-12's trigger fires; OTLP export and a trace comparison view; a public write-up of the approval model, the module contract and the measured token budgets.

## Explicitly excluded from the MVP

- Jira, code hosts, personal calendar, personal email. Work calendar and work email never (D4).
- Allowing a permission request from the dashboard (D14). Standing grants (`updatedPermissions`), `updatedInput`, runs in `bypassPermissions` mode.
- Parsing Claude Code transcripts.
- Any write by Friday itself other than new vault notes behind approval. No claude-mem writes (D9). Write-capable runs start only after approval.
- Editing existing notes and the consistency check (L13); daily-note updates (not planned); vault commits (the owner's end-of-day command only, D16).
- Vault and claude-mem conflict detection, claude-mem writes, the link index (L13).
- The per-request tool selector, `request_tools`, the tool-search benchmark, SDK tool search (D9, ADR-12).
- The samples-freshness CI gate (L14).
- Scheduled or background automation beyond the conversation summary and trace retention.
- Live widgets (L14); custom widget, tap-to-ask, `interview_prep`, phone layout, browser notifications (L20); `person` and `kanban` blocks in use (L14); the `quote` block; a month-grid `calendar` block.
- Conversational voice, VAD, barge-in, paid voice providers, voice approval.
- Model routing beyond the summary call (ADR-10). The role-to-model resolver of ADR-026 selects a model per role but changes no default, so this exclusion stands.
- Postgres, Redis, Celery, vector stores, OTLP export. (An earlier exclusions list also named Docker, which contradicts D19; this list leaves it out, see P7.)
- Remote access, multi-user, mobile layout beyond basic responsiveness.
- Approve-and-edit, automatic approval of any kind.
- Any URL-fetch or web-search tool (L18).
- Live-session messaging switched on before its gate opens (D24).
- Running Friday outside containers, or any host action not executed by the companion (D19).
- A workflow engine (ADR-17) and a durable event queue (ADR-16).

## Decide now (hard to change) versus safe to defer

| Decide now | Why it is hard to change later | Where decided |
|---|---|---|
| Container and companion split, typed companion operations, HMAC channel | every host-touching feature and every security argument depends on it | D19, D26, ADR-18 |
| Lean agent login mechanics (credentials mount or companion fallback) | decides where the lean agent runs and what the container can read | D25, D27, A29 (L3 spike first) |
| Companion socket transport | the channel every later layer uses | A25 (L3 spike) |
| Approval model: out-of-loop proposals, hash binding, compare-and-set, human-only approval | every write path is built on it | D9, D23, ADR-9 |
| The `schema/` contract and the closed block set | frontend and server are both generated from it; mocks are checked against it | D28; the caps and rules are in [api.md](api.md) |
| Data-class labels on every item and on working memory | retrofitting labels means re-labelling stored data | D4, D11 |
| Context ownership: fresh `query()` per request with Friday-owned memory, or the warm-client fallback | a redesign if A6 fails | ADR-11, A6 (decided in L4 before L6) |
| `AgentRuntime` boundary: only `core/runtime/` imports the SDK; the contract is provider-neutral and the execution wrapper is the tool gate | provider coupling (T1) | ADR-1, ADR-025 |
| SQLite on a named volume, one process | storage and concurrency model | ADR-3 |
| Public repo and synthetic fixtures | leaked real data cannot be recalled | D8 |
| Event invariant: events carry no content and trigger no side effects | the safety of every subscriber | S-N9, ADR-16 |
| Backup and rollback approach | migrations from L3 onward should run with a recovery path | ADR-019, ADR-023 (Proposed) |

| Safe to defer | Trigger or layer |
|---|---|
| Per-request tool selector, tool search | ADR-12 trigger |
| Model routing beyond the summary | ADR-10 trigger |
| Workflow engine, durable queue | L19 (ADR-17, ADR-16) |
| OTLP export | a second tool or process |
| Embedding index for the vault | ADR-6 trigger |
| Paid voice providers | ADR-8 trigger |
| Alembic | about 20 tables or Postgres |
| Subagent budget enforcement | over budget in more than 10 percent of runs over two weeks |
| Permission allow path | L12, after spike and security review |
| Messaging switched on | D24 gate |
| Jira, code hosts, calendar, email, research | L14 to L18 |
| Light theme | after the MVP (token file is structured for it) |
| Phone layout, browser notifications | L20 |

## Risks

Carried from the design's risk register, shortened. Likelihood and impact as rated there.

| Risk | L / I | Mitigation |
|---|---|---|
| Subscription terms gray area for a personal program on the SDK | medium / high | accepted owner risk; exit path `ANTHROPIC_API_KEY` with no code change |
| Work material passes to the provider under a personal subscription | certain / medium | accepted (D4); labelled, kept out of Personal notes, 7-day payload retention, one switch to turn off |
| Login expiry breaks Friday silently | high / medium | health check, board alert 7 days ahead if readable, optional `claude setup-token` |
| `--bare` becoming the headless default | medium / high | pinned versions, release notes checked before upgrades, API-key exit path tested |
| No stability guarantee for headless flags | medium / medium | all SDK use in `core/runtime/claude_sdk.py`, checks on upgrade |
| SDK isolation incomplete (A11) | medium / high | L4 evidence checks, decided with the owner before L6 |
| Shared plan limits, now including heavy full-setup runs | high / medium | budgets, delegation only when it pays, `haiku` summaries, runs measured separately, at most 2 at once, 200,000-token alert |
| claude-mem shapes and project field unverified (A3, A4) | medium / medium | `make contract`; unclassifiable records are work |
| Public repo leaks real data | low / high | synthetic fixtures, secret scan, local-only contract checks, demo rule (D8) |
| Docker Desktop socket mounts and loopback reach (A25) | medium / medium | L3 spike with named fallbacks |
| The companion is privileged host code | medium / high | typed operations, HMAC, executes only confirmed proposals, own security reviews (L6, L10) |
| The container can read the subscription credential (D25) | medium / high | only that file, read-only; non-root, read-only root; no outbound tool |
| Slow drvfs reads of vault and career repo | medium / low | small vault, INDEX first, reference cache |
| First frontend for the owner; HUD readability; originality | medium to high / medium | closed block set, style guide, contrast and reduced-motion checks, original artwork (D18) |
| Preview sets expectations; mocks hide real-data problems | medium / medium | one schema for mocks and server, golden check in L8, required edge scenarios |
| Nested delegation may not work (A1) | medium / low | no delegation in the MVP |
| Atlassian connector path | high / medium | A10, v2 adapter in L14 |
| Prompt injection through any source or working memory | high / high | structural defenses, injection tests per source, live evals S6 and S23 |
| Local voice too slow | medium / medium | L11 benchmark first, Piper, ADR-8 trigger |
| Answering a permission request from a web page, a squatted port or a misclick | medium / high | deny only, Unix socket with nonce and HMAC, confirmed human click, binding hash, rendering rules, silence means no decision |
| Hooks in the owner's global setup; hook feed carries every session's data | medium / medium | reviewed install by the owner (D20), five events, field allowlists, bodies never logged; the helper always exits 0 and is removable in one step |
| Unstable or undocumented Claude Code interfaces | high / medium | L5 spikes with a fallback each; transcripts never parsed |
| A listed repo turns hostile after a pull | medium / high | owner-edited allowlist, realpath checks, trust-file check |
| `acceptEdits` runs write persistence points | medium / high | path denies (A22), post-run hash check |
| Run output contains repo secrets | medium / medium | redactor on excerpts; permission inputs never stored; full-setup claude-mem records outside Friday's control (A16) |
| Concurrent Claude Code config-directory locking undocumented | medium / medium | at most 2 runs |
| WSL2: Windows processes reach the ports and the WSL home | medium / medium | recorded as a limit of the controls |
| Local state lost without a backup | not rated in the design | ADR-019 (Proposed) |

Technical debt carried: character-based token estimates; keyword vault retrieval until ADR-6's trigger; hand-written migrations; every request pays all enabled schemas; outcomes learned one turn late (ADR-9); possible template duplication until A9; inbox captures found by listing the folder; no approve-and-edit; every deferral needs a named trigger, and one without a trigger is logged as debt.
