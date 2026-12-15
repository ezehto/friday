# Module architecture

Covers request section 4. Mechanism: in-repo modules with a declarative Python manifest, collected into one static registry at startup (ADR-5). The registry indexes capabilities, tools, agents, widgets and approval rules from the manifests, so it is a capability registry and a tool registry, both fed by manifests. There is no dynamic plugin loading, no entry points and no third-party code.

## The modular core

| Core part | Responsibility | Changes when a module is added? |
|---|---|---|
| Registry (`core/registry/`) | loads `modules/__init__.py:MODULES`, validates manifests, checks required adapter protocols at startup, refuses write tools on agents | no |
| Execution wrapper (`core/registry/execute.py`) | the one place tools run: allowlist check, input validation, timeout, handler, redaction, data-class label, untrusted envelope, trim to `max_result_chars`, trace span; for `approval=required` it calls `preview` and stores a proposal instead of executing | no |
| Approval service (`core/approvals/`) | proposals, compare-and-set execution, verify, audit (ADR-9) | no |
| Widget service (`core/widgets/`) | normalize, validate, recipe, blocks, board store | no, unless a new block is needed (a core change with its own review) |
| Context, tracing, events, security | working memory, spans, bus, envelope, redactor, path rules | no |

The core does not change when a module is added, except when the module needs a new block kind.

## Manifest contract

`modules/<name>/manifest.py`, a Pydantic `ModuleManifest`:

| Field | Content |
|---|---|
| `name`, `version`, `description` | |
| `scope` | `personal`, `work` or `mixed` (vault and claude-mem modules label per item). The work-sources setting disables work items and work modules (D4). |
| `default_enabled` | bool |
| `capabilities` | `[{id, description, tools[]}]`; cost reports group spend by capability through the tools called |
| `tools` | `[ToolSpec]`, including `preview`, `execute` and `verify` for approval-required tools |
| `agents` | `[AgentSpec]`, optional ([agents.md](agents.md)) |
| `workflows` | `[{id, capability, prompt_file}]`: a named instruction fragment added to the system prompt while the module is enabled; no workflow engine (ADR-17) |
| `integrations` | adapter protocols required, checked at startup |
| `approvals` | per-tool minimum approval; settings can tighten, never loosen (D9) |
| `data` | tables the module owns, prefixed `<module>_`, with migrations under the module |
| `widgets` | `[WidgetType(name, one_line, fields_model, recipe, samples)]` |
| `voice_phrases` | example spoken requests. They do not route: the transcript takes the same path as typed text. They feed voice tests, eval routing prompts, STT vocabulary hints where supported (unverified for Moonshine) and the selector if ADR-12's trigger fires |
| `settings_model` | Pydantic model stored in `module_settings` |
| `tests` | path to the module's tests; registration fails CI if required test files are missing |

`ToolSpec` fields:

| Field | Purpose |
|---|---|
| `name` | snake_case, unique, exposed as `mcp__friday__<name>` |
| `description` | at most 160 characters |
| `input_model` | Pydantic model with a flat schema: no `oneOf`, `anyOf` or `enum`, never stricter than the handler's validation |
| `handler` | async `(input, ctx) -> ToolResult`, for `approval=none` |
| `risk` | `read` (no side effects), `draft` (side effects only in Friday's own tables), `write` and `destructive` (side effects outside Friday) |
| `approval` | `none` or `required`; `required` is forced for `write` and `destructive` |
| `preview` | for `approval=required`: renders the proposal text and may run checks (such as the secret scan) with no side effect outside Friday |
| `execute` | for `approval=required`: called only by the approval service after approval, never by the model loop |
| `verify` | for `approval=required`: re-reads the target after execute |
| `verify_can_decide` | proposed in ADR-021: whether `verify` can tell if an interrupted execute ran; `session_send` and `run_cancel` declare false |
| `data_class` | `personal`, `work`, or `per_item` |
| `timeout_s`, `max_result_chars` | default 10 s and 8,000 characters; longer results are trimmed with a "truncated, call with section=" hint |
| `idempotent` | gates automatic retry |
| `live_ok` | from L14: marks read, idempotent tools that live widgets may re-run (S-N10) |

## How a module talks to the orchestrator

Modules never call the orchestrator and the orchestrator never calls a module directly. The contract is:

1. At startup the registry reads the manifest and registers its tools, agents, widgets, workflows and settings.
2. Per request the runtime exposes every tool of every enabled module to the lean agent as `mcp__friday__<name>` (ADR-12), and adds enabled workflow fragments to the system prompt.
3. When the model calls a tool, the execution wrapper first checks the name against the request's allowlist, which the orchestrator fixed before the model ran, and refuses and traces any name outside it, whichever runtime called (ADR-025). It then runs the module's handler with a context object (`ctx`) that carries the request's trace, data class, settings and adapters. The handler returns a `ToolResult`; it never touches tracing or permissions itself.
4. Board tools (`board_show`, `board_update`, `board_remove`) render the module's widget types through its recipes.
5. A module that needs a host capability calls an adapter, and the adapter calls a typed companion operation.

## Diagram: module and plugin structure

```mermaid
flowchart LR
  List["MODULES list"] --> Reg["Registry"]
  M1["Module manifest"] --> Reg
  Reg --> TReg["Tool registry"]
  Reg --> WReg["Widget types and recipes"]
  Reg --> AReg["Agent specs"]
  Lean["Lean agent"] -->|"tool call"| Wrap["Execution wrapper"]
  TReg --> Wrap
  Wrap --> Handler["Module handler"]
  Handler --> Adapter["Adapter protocol"]
  Adapter --> Comp["Companion operation"]
  Wrap -->|"approval=required"| Approvals["Approval service"]
  Wrap --> Trace["Trace span"]
```

## Enable, disable and replace

| Action | How | Effect |
|---|---|---|
| Enable or disable | Modules view toggle, stored in `module_settings`; audit row written | Tools, widget pack descriptions, workflow fragments and agents of a disabled module disappear from the next request. Live widgets (L14) re-check enablement on every run. |
| Turn off work sources | one setting (D4, default on) | Work paths, work-project records, work modules (Jira) are excluded from retrieval |
| Replace an implementation | write a new adapter behind the same protocol and point the module at it | No core change; the contract check for the adapter must pass |
| Remove | delete the module folder and its line in `MODULES` | Its `<module>_` tables stay until a migration drops them |
| Add | the process below | |

Add-a-module process:

1. Write a one-page module brief (capabilities, sources, risks) and an ADR if it adds an integration.
2. Copy `modules/_template` to `modules/<name>`.
3. Fill in the manifest. Implement adapters behind existing protocols or add one protocol.
4. Add widgets as recipes over existing blocks. A new block is a core change with its own review.
5. Write tests: tool unit tests, the contract check for each adapter (synthetic in CI, live in `make contract`), the schema budget test, approval tests for each write tool, one scripted-agent scenario, one injection case for each external source.
6. Add the module to `modules/__init__.py:MODULES` (one line).
7. Run `make check`. Demonstrate it, review it, merge it.

## Module cards

Status: MVP modules are built in L6 to L10; others are post-MVP layers. Tool names are from the design; where the design names only a capability, the card says so.

### core (always on)

| Aspect | Content |
|---|---|
| Purpose | General board and delegation tools every request can use |
| Responsibilities | `board_show`, `board_update`, `board_remove` (current-request rule); `delegate`; the core widget pack (`stat`, `chart`, `table`, `task_list`, `progress`, `facts`, `note`, `list`, `timeline`) and server-made widgets (`alert`, `task_queue`) |
| Inputs | widget fields from the model; delegation briefs |
| Outputs | blocks on the board; validated subagent results |
| Dependencies | widget service, registry |
| APIs and tools | `board_show`, `board_update`, `board_remove`, `delegate` |
| Data owned | board and widget rows (core tables) |
| Talks to the orchestrator | as tools through the wrapper |
| Enable, disable, replace | cannot be disabled; packs are described only when their module is enabled |

### demo (L6, test fixture)

| Aspect | Content |
|---|---|
| Purpose | Prove the registry and the approval gate end to end before any real write |
| Responsibilities | one read tool, one draft tool, one write tool against a temp file in the container |
| Data owned | none outside the temp file |
| Enable, disable, replace | test and demo use only |

### knowledge (MVP, L7)

| Aspect | Content |
|---|---|
| Purpose | Answer from the vault and claude-mem, Personal and Work, with layered retrieval and class labels; capture new notes behind approval |
| Responsibilities | layered vault reads, claude-mem three-step retrieval, staleness flags, the duplicate check, new-note drafts and proposals (decision, lesson, capture) |
| Inputs | queries, note paths, layer and section requests |
| Outputs | enveloped, labelled tool results; note proposals |
| Dependencies | `VaultReader` (`vault_fs`), `VaultWriter` and `MemorySource` through the companion, `is_work`, `hub_for` |
| APIs and tools | `knowledge_search`, `knowledge_read`, `memory_search`, `memory_timeline`, `memory_get`, `draft_note`, `propose_note` |
| Data owned | reference cache entries for vault metadata and claude-mem summaries |
| Talks to the orchestrator | tools through the wrapper; `propose_note` returns a proposal id |
| Enable, disable, replace | the work-sources setting removes Work paths and work records; a later embedding index would replace the ranking only (ADR-6 trigger) |

### projects (MVP, L9)

| Aspect | Content |
|---|---|
| Purpose | Project status, blockers, standups and work history |
| Responsibilities | read hubs and Handoff sections, claude-mem `work_state`, hardened git logs; `project_status` cards with risks and milestones where hubs have them (A23); `work_timeline`; `standup`; owns the `work-historian` subagent |
| Inputs | project names, date ranges |
| Outputs | `project_status`, `work_timeline`, `standup` widgets |
| Dependencies | `VaultReader`, `MemorySource` (`work_state_read`), `RepoHistory` |
| APIs and tools | project and hub reads (names set at L9), `git_log`, `standup_collect(since)`, `memory_search`, `memory_get` |
| Data owned | none beyond the reference cache |
| Talks to the orchestrator | tools; `delegate("work-historian", brief)` |
| Enable, disable, replace | Jira (L14) extends the standup; a code-host module (L15) adds pull request and CI status |

### career (MVP, L9)

| Aspect | Content |
|---|---|
| Purpose | Career progress and "What should I learn next?" |
| Responsibilities | parse the career-roadmap repo (read-only, D6) and search vault career notes. Tension T3 with the owner's original scope: the scope put the roadmap in the second brain or a career module; D6 makes the career-roadmap repo the source of truth, a read-only source Friday never edits, and vault career notes a second source |
| Inputs | week, query, count |
| Outputs | `career_progress`, `learning_roadmap` widgets |
| Dependencies | `career_fs` over the `/career` mount, `VaultReader` |
| APIs and tools | `career_plan_read(week?)`, `career_notes_search(query)`, `career_next(n)` |
| Data owned | parsed plan keyed by the repo's git HEAD (reference cache) |
| Enable, disable, replace | `interview_prep` widget arrives in L20 |

### daily_focus (MVP, L9)

| Aspect | Content |
|---|---|
| Purpose | "What should I focus on today?" |
| Responsibilities | a workflow prompt fragment that combines work_state, hub Handoffs, the daily note and the career plan |
| Outputs | `daily_focus` widget |
| Dependencies | the knowledge, projects and career tools |
| APIs and tools | no own tools in the design; a workflow fragment and the widget type |
| Enable, disable, replace | gains an optional `schedule[]` field with the calendar (L16) |

### claude_code (MVP, L10)

| Aspect | Content |
|---|---|
| Purpose | The Claude Code bridge: runs, sessions view, messaging, permission view (D13) |
| Responsibilities | handoff proposals in `ask` and `task` mode, run rows and lifecycle, sessions list, message drafts behind the D24 gate, the Permissions view (deny only, D14), the `claude_run` widget |
| Inputs | repo keys, briefs, session ids, hook events forwarded by the companion |
| Outputs | proposals, `claude_run` and `task_queue` widgets, run and session events |
| Dependencies | `ClaudeCodeRunner`, `SessionSource`, `SessionMessenger` through the companion |
| APIs and tools | `claude_handoff` (proposal), `claude_run_result` (read), `sessions_list` (read, status only), `session_message_draft` (write, proposal, only while messaging is on) |
| Data owned | run rows, session rows, the hook-event log metadata (7 days) |
| Talks to the orchestrator | tools; run state arrives as `run.updated` events |
| Enable, disable, replace | messaging and the permission view each sit behind a module setting that stays off until its security review passes |

### Post-MVP modules

| Module | Layer | Purpose | Tools and adapters | Data class |
|---|---|---|---|---|
| `jira` | L14 | tickets, attention list, sprint, standup extension | `atlassian_mcp` adapter behind `TaskTracker`; 4 wrapped tools: search, get, comment-draft, transition-draft (A10) | always work |
| code hosts | L15 | pull request and CI status on project cards | `CodeHost` with `github` (`gh` CLI) and `gitlab` (`glab` CLI or REST) through the companion | from the repo's `repos.toml` class |
| `calendar` | L16 | schedule, meetings, focus time, week planning | `google_calendar` behind `CalendarSource`, personal only | personal |
| `email` | L17 | "Summarize my important emails" | `gmail` behind `MailSource`, personal only, read-only first; sending needs its own ADR | personal |
| `research` | L18 | public-web questions with cited summaries | `researcher` agent with `web_search` and `web_fetch` behind `WebSource`; `research_propose(brief, queries)` | per brief |
| automation | L19 | morning brief, weekly review, scheduled checks, reminders | the workflow engine of ADR-17 | per run |
