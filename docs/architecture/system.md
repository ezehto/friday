# System architecture and core components

Covers request sections 1 (system architecture) and 2 (core components). Decision ids (D1 to D28) and ADR ids are defined in [index.md](index.md) and [adr/README.md](adr/README.md).

## 1. System architecture

### What Friday is

Friday is a single-user assistant that runs on the owner's own PC, bound to `127.0.0.1` (D3). It reads the owner's existing sources (an Obsidian vault, the claude-mem memory worker and git in the MVP; Jira, calendar and email later), answers with one short spoken or written line, and shows the detail as validated widgets on a HUD-style dashboard (D18). Work that needs the owner's own Claude Code setup is handed to Claude Code through a host companion (D12, D13). Every sensitive action needs the owner's approval (section 10 in [security.md](security.md)).

Friday holds no knowledge of its own. The vault, claude-mem and Claude Code are siblings under Friday, not layers of a stack (D2). Friday keeps only its operational state (conversations, traces, proposals, runs, boards, settings, audit) in SQLite (ADR-3).

### Components at a glance

| Component | Runs where | Role |
|---|---|---|
| Browser dashboard | the owner's browser, `http://127.0.0.1:8740` | Chat, widget board, Approvals, Sessions, Permissions, Traces, Modules and style guide views, push-to-talk. Draws only validated blocks; never runs anything the model wrote. |
| `friday` container | one compose service (D19, ADR-18) | FastAPI backend: orchestrator, runtime, registry, approval gate, widget validator, trace store, event bus. Also the lean agent (Claude Code CLI and Agent SDK), the built dashboard, SQLite on the `friday-data` volume and the local voice models on `friday-models`. This is the part exposed to the browser and to untrusted content. |
| Lean agent | inside the container | Claude Agent SDK for Python on the owner's subscription login (D1, D25). A fresh run per request with Friday's own system prompt and only Friday tools. One narrow subagent, `work-historian`, proves delegation. |
| `friday-host` companion | a host process running as the owner | The only part that touches the host: Claude Code sessions and runs, hooks, live-session messaging, vault writes, `is-work`, git reads and the claude-mem read proxy. Executes a host action only after the owner confirms it on its own page, `http://127.0.0.1:8741` (D26). |
| Claude Code bridge | the `claude_code` module, executed through the companion | Hands development, reviews and documents to Claude Code with the owner's full setup in an allowlisted repo, shows his sessions, messages opted-in sessions (behind the D24 gate) and shows permission requests, which the MVP can only deny (D14). |
| Owner's Claude Code sessions | the host | Terminal, background and Friday-started sessions. Their `command` hooks report to the companion through `friday-hook` over a Unix socket. |
| Sources of truth | the host | The vault (read-only mount into the container; writes through the companion), claude-mem (through the companion), git (through the companion), the career-roadmap repo (read-only mount). |

### Communication and boundaries

| From | To | Channel | Boundary rule |
|---|---|---|---|
| Browser | container | HTTP for actions, `/ws/session` for events, `/ws/voice` for audio | Session cookie, synchronizer CSRF token, `Origin`, `Sec-Fetch-Site` and `Host` checks; no action travels over a WebSocket ([api.md](api.md)) |
| Browser | companion confirm page | HTTP on `127.0.0.1:8741` | Its own login, cookie, CSRF token and Origin check; a dashboard script cannot read, frame or post to it (D26) |
| Container | companion | Unix socket bind-mounted at `/run/friday-host/host.sock` | One JSON line per request with an HMAC, a nonce and a timestamp; typed, versioned operations only ([api.md](api.md)) |
| Container | model provider | the lean agent's CLI, outbound HTTPS | The owner's subscription login from the read-only mounted credentials file (D25, A29) |
| Container | `ollama` container (L22, optional, planned) | HTTP on an internal network, no published port | No credential and no `Authorization` header; the service has no internet route while serving and cloud features are off (ADR-027, ADR-018 amendment) |
| Claude Code hooks | companion | `friday-hook` to the Unix socket `hook.sock` in a 0700 directory | Nonce plus HMAC proof of the hook secret; field allowlists; never HTTP (ADR-15) |
| Companion | claude-mem, git, vault script, Claude Code CLI | loopback HTTP, subprocess argument lists | Fixed routes and allowlisted verbs, never a shell |
| CLI (`friday ...`) | backend | container-local Unix socket `/run/friday/cli.sock` | Read-only: reads, chat requests and the login-URL command; holds no approve-capable credential |

Trust boundaries (from the design's security section): (1) browser to container, (2) container to the model, (3) container and companion to each source, (4) model output to the page, (5) model tool calls to side effects, (6) container to companion. Inbound content crossing boundary 3 is untrusted data. Model output crossing 4 and 5 is untrusted input to the validators and the approval gate.

### High-level diagram

```mermaid
flowchart LR
  Owner["Owner"] --> Browser["Browser dashboard (127.0.0.1:8740)"]
  Owner --> Confirm["Companion confirm page (127.0.0.1:8741)"]
  Browser -->|"HTTP and WebSocket"| Backend["friday container: FastAPI backend"]
  Backend --> Lean["Lean agent: Agent SDK and CLI"]
  Lean -->|"HTTPS"| Model["Model provider"]
  Backend --> DB[("SQLite on friday-data")]
  Backend -->|"read-only mount"| Vault["Obsidian vault"]
  Backend -->|"Unix socket, HMAC"| Host["friday-host companion"]
  Confirm --> Host
  Host --> Mem["claude-mem worker"]
  Host --> Git["git repos in repos.toml"]
  Host --> CC["Owner's Claude Code sessions"]
  CC -->|"command hooks"| Host
```

### Request flow (text)

A route receives a message. The orchestrator queues it behind any running request of the same conversation, loads the conversation summary, task state and last 4 turns, and runs the lean agent's `query()` with the tools of all enabled modules (ADR-11, ADR-12). Tool calls go through the registry's execution wrapper (permission check, timeout, data-class label, untrusted envelope, trace span). Tools that need host data call the companion through `host_client`. Approval-required tools return a proposal id instead of acting (ADR-9). Final text and board changes stream to the browser. The summary call runs and the request closes with `request.finished`. Detail in [tasks-and-workflows.md](tasks-and-workflows.md).

### Handoff flow

The lean agent calls `claude_handoff`. The container creates a proposal and registers it with the companion, which stores the arguments, computes their hash and renders its own preview. The owner confirms on the companion page. The companion starts the run in the allowlisted repo (`ask` through the SDK, `task` through `claude --bg`). Hooks and `claude agents --json` update the run, and the companion forwards events to the container. At the first Stop the container draws a `claude_run` widget and posts a one-line reply. Detail in [integrations.md](integrations.md).

### Architecture principles

Carried from the design, where they are numbered P1 to P11; here they are PR1 to PR11 so they cannot be confused with Proposed changes. They are constraints on every component.

| Id | Principle |
|---|---|
| PR1 | Friday owns control, the SDK owns the loop. Tool exposure, permissions, approvals, validation and tracing are Friday code, tested without a model. Amended 2026-12-16 (ADR-027): this holds for the Claude runtime; a local model runs on Friday's own loop in `OllamaRuntime`, and control stays in Friday code. |
| PR2 | Deny by default for the lean agent: no built-in SDK tools, only tools of enabled modules, the execution wrapper refuses everything else (ADR-025; `can_use_tool` stays as an extra layer). Full-setup runs follow the owner's own settings; Friday adds only outer controls (repo allowlist, one-click proposal per handoff, read-only tool list for `ask`, a permission view that can only pass on a human deny in the MVP). |
| PR3 | Data, not instructions. Tool results and working memory are wrapped and labelled untrusted. Safety rests on capabilities and approvals; the prompt only helps. |
| PR4 | References over copies. Friday stores source references and disposable derived summaries, each stamped with a source version. |
| PR5 | Smallest context that works: layered retrieval, a measured tool set, summaries plus task state instead of full history. |
| PR6 | Closed rendering: model, widget, validator, recipe, blocks, page. Nothing else reaches the page. |
| PR7 | Measure before optimizing. Model routing, caching, tool search and per-request tool selection stay off until a measurement justifies them. |
| PR8 | YAGNI with named triggers. Every postponed component has a stated trigger. |
| PR9 | Supported interfaces only. Session state comes from `claude agents --json` and hooks. Transcripts are never parsed. |
| PR10 | Scalable for one user: more modules, tools, widgets, sources and history without core changes and without token use growing with them. It does not mean multi-user, multi-tenant or cloud scale. |
| PR11 | Privileged work on the host only. The container never holds a capability that changes the host; the companion executes host actions only after the owner's confirm on its own page (D19). |

Non-goals: multi-user, multi-tenant, remote access or cloud hosting; a knowledge store of its own; replacing Claude Code, the vault commands or claude-mem; autonomous actions without approval; a plugin marketplace or third-party code; work email and work calendar (D4); paid voice services (D10); reading Claude Code transcripts or any interface its docs call internal.

## 2. Core components

Each row names the component, where it lives in the code layout ([repository.md](repository.md)), the layer that builds it and the file with the detail.

| Component | Code | Layer | Detail |
|---|---|---|---|
| Orchestrator agent | `core/orchestrator.py`, `core/runtime/` | L4 | [agents.md](agents.md) |
| Subagents | `AgentSpec` in module manifests, core `delegate` tool | L9 | [agents.md](agents.md) |
| Conversational interface | dashboard conversation drawer, `POST /api/messages`, `/ws/session`, CLI `friday chat` | L4 (CLI), L8 (dashboard) | [api.md](api.md) |
| Voice interface | `voice/`, `/ws/voice`, browser AudioWorklet | L11 | this file, below |
| Task and job processing | asyncio tasks in the backend process, proposals, run rows | L4 to L10 | [tasks-and-workflows.md](tasks-and-workflows.md) |
| Tool and API integrations | registry, execution wrapper, adapters, companion operations | L6 onward | [modules.md](modules.md), [integrations.md](integrations.md) |
| Memory and context | `core/context/`, vault and claude-mem adapters | L4, L7 | [memory-and-context.md](memory-and-context.md) |
| Project and task management | `projects` module (hubs, work_state, git), Jira later | L9, L14 | [modules.md](modules.md) |
| Notifications | `alert.raised` events, `alert` widget, top-bar tray | L8, L10 | [observability.md](observability.md) |
| Authentication and authorization | `api/auth.py`, `core/security/`, companion confirm page | L3, L6 | [security.md](security.md) |
| Configuration and settings | `config.py` (pydantic-settings, `FRIDAY_` prefix), `module_settings`, `repos.toml` | L3, L6 | this file, below |
| Logging, monitoring, error handling | structlog JSON, trace store, health endpoints, adapter degradation | L3, L4 | [observability.md](observability.md) |

### Orchestrator agent

The orchestrator receives every request (typed, spoken or CLI chat), queues it per conversation, assembles context, runs the lean agent through the `AgentRuntime` protocol (`ClaudeSdkRuntime` in production, `ScriptedRuntime` in tests, and from L22 `OllamaRuntime` for local models, ADR-027), records spans and closes the request with one outcome. The lean agent decides whether to answer, delegate or hand off, under the routing table in [agents.md](agents.md). The runtime is the Claude Agent SDK (D1, ADR-1) inside a hybrid design (D12, ADR-13).

### Subagents

Friday's own narrow agents, declared in module manifests, never created by the model. Read and draft tools only, stateless, depth 1, output validated against a schema. One in the MVP: `work-historian`. A full-setup Claude Code run is not a subagent ([agents.md](agents.md)).

### Conversational interface

One rolling conversation with a "New" button. Requests in a conversation run one at a time from a queue. Chat text is sent with `POST /api/messages`; replies and board changes arrive as events on `/ws/session`. Every interface (dashboard, CLI, later others) is a client of the same session protocol, never a separate agent path, and none but the owner's browser holds an approve-capable credential.

### Voice interface

Push-to-talk in the dashboard, a short spoken reply, detail on the board (D5). Free and local only: Moonshine v2 streaming STT and Kokoro TTS, Piper as the lighter option, on CPU in the container, behind three protocols (`SttProvider`, `TtsProvider`, `Transport`) (D10, ADR-8). The browser captures audio with an AudioWorklet while the button is held and streams PCM16 16 kHz mono over `/ws/voice`. The transcript takes the same path as typed text. A transcript can never approve anything, and the spoken line is capped at 200 characters. Voice is disabled cleanly when the models are not installed. Models live on the `friday-models` volume, fetched by `friday models fetch`, not baked into the image. L11 starts with a benchmark on this PC and sets its targets from it. Conversational voice with barge-in (Pipecat in the same process) is L21.

### Task and job processing

No broker, no job queue. Background work runs as asyncio tasks in the backend process: the summary call, `retention_task`, adapter refresh, run reconciliation, research jobs (L18). Durable multi-step actions use the approval pipeline (draft, proposal, execute, verify, record) and run rows. There is no workflow engine in the MVP (ADR-17); scheduled work arrives with automation in L19. Detail in [tasks-and-workflows.md](tasks-and-workflows.md).

### Tool and API integrations

Tools are declared as `ToolSpec` entries in module manifests and executed by one wrapper. Core code depends on small adapter protocols (`VaultReader`, `MemorySource`, `RepoHistory`, `ClaudeCodeRunner` and others); modules bring implementations. Host-touching adapters call typed companion operations. Detail in [modules.md](modules.md) and [integrations.md](integrations.md).

### Memory and context

Working memory (summary, task state, last 4 turns) is Friday's own, in SQLite, with data-class and trust labels. Long-term memory is the owner's: the vault and claude-mem, read in layers and written only through approved proposals. Detail in [memory-and-context.md](memory-and-context.md).

### Project and task management

The `projects` module reads vault hubs, claude-mem `work_state` and git logs (L9). Friday never writes `work_state`; the Claude Code sessions own it. Jira arrives in L14 as work-class data.

### Notifications

`alert.raised` events from login expiry, adapter or companion degradation, plan limit, over-budget requests, run results, sessions waiting for permission and proposals about to expire. They appear as a server-made `alert` widget and in a top-bar tray with unread counts. Text is fixed and generic (no titles, repo names, session text or work content). Browser notifications come after the MVP (L20). No sound, email or phone push.

### Authentication and authorization

Single user. Authentication proves the owner's browser session (one-time login URL, `HttpOnly` cookie, CSRF token). Authorization covers what the agent, tools, subagents and full-setup runs may do: deny-by-default tools, risk levels, approvals, the repo allowlist and the companion's typed operations. Only the owner approves. Detail in [security.md](security.md).

### Configuration and settings

| Kind | Where | Who changes it |
|---|---|---|
| Process settings | environment variables with the `FRIDAY_` prefix, read by pydantic-settings (`config.py`) | the owner, through compose files |
| Module settings | `module_settings` table, one Pydantic `settings_model` per module; includes the work-sources setting (D4, default on) and the messaging setting (D24, default off) | the owner, in the Modules view; settings may tighten approval, never loosen it (D9) |
| Repo allowlist | `repos.toml` in the companion's config directory | only the owner, by hand or with `friday-host repos add`; Friday never writes it |
| Secrets | compose secrets for the container, 0600 files for the companion | the owner ([security.md](security.md)) |
| Hook entries | the owner's global Claude Code settings file | only the owner, from `friday-host hooks print` after a dated backup (D20) |

Settings keys (from the design's L3 and L4 specification; defaults are Design calls):

| Key | Default | Meaning |
|---|---|---|
| `FRIDAY_DEV` | `false` | dev mode: reload, the Vite dev origin accepted, verbose logs |
| `FRIDAY_BIND` / `FRIDAY_PORT` | `0.0.0.0` / `8740` | inside the container; published as `127.0.0.1:8740` |
| `FRIDAY_DATA_DIR` | `/data` | the named volume, checked at startup |
| `FRIDAY_CLAUDE_CONFIG_DIR` | `/data/claude` | the lean agent's own Claude Code config directory (A28) |
| `FRIDAY_SDK_CWD` | `/data/sdk-cwd` | empty working directory for lean runs |
| `FRIDAY_HOST_SOCKET` | `/run/friday-host/host.sock` | companion channel |
| `FRIDAY_CLI_SOCKET` | `/run/friday/cli.sock` | read-only CLI socket |
| `FRIDAY_VAULT_DIR`, `FRIDAY_CAREER_DIR` | `/vault`, `/career` | read-only mounts |
| `FRIDAY_OLLAMA_URL`, `FRIDAY_MODEL_LOCAL` | empty, empty | L22, planned: an empty URL means the local provider does not exist (no health row, no picker, no retry button); `FRIDAY_MODEL_LOCAL` is the model that "Retry on local" uses (ADR-027) |
| `FRIDAY_MODEL_MAIN`, `FRIDAY_MODEL_SUMMARY` | `sonnet`, `haiku` | ADR-10; the value is `provider:model`; a value with no colon means Claude, and a colon needs a known, enabled provider (ADR-026) |
| `FRIDAY_REQUEST_TIMEOUT_S`, `FRIDAY_SUMMARY_TIMEOUT_S` | `120`, `30` | a summary that times out keeps the previous summary and marks it stale |
| `FRIDAY_RETENTION_INTERVAL_S` | `3600` | `retention_task` |
| `FRIDAY_WORK_SOURCES`, `FRIDAY_MESSAGING_ENABLED` | `true`, `false` | module settings defaults (D4, D24) |
| `FRIDAY_LOG_LEVEL` | `info` | structlog |

The L3 plan adds `FRIDAY_HOST_KEY_FILE` (default `/run/secrets/host_key`) and, for the companion, `FRIDAY_HOST_CONFIG_DIR` and `FRIDAY_HOST_STATE_DIR`.

### Logging, monitoring and error handling

Structured JSON logs to stdout with `trace_id` on every line (structlog). OpenTelemetry-shaped traces and spans in SQLite. `GET /health` for the compose healthcheck and `GET /api/health` for the full status. Adapters raise typed `AdapterError`s and are marked degraded after 3 consecutive `unavailable` errors. Per-failure handling (tool error, timeout, transient model error, plan limit, expired login, wall clock, `max_turns`) is in [observability.md](observability.md).
