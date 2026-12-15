# Task and workflow execution

Covers request section 6. The MVP is request-driven: Friday does work only when the owner asks. There is no workflow engine and no job queue in the MVP (ADR-17, D9). A workflow today is a capability with a prompt fragment and tools, run by the lean agent, plus the approval pipeline (draft, proposal, execute, verify, record) for anything with side effects, and run rows for handoffs.

## Lifecycle

Every request goes through the same six stages. The stage names are the owner's; the mechanism is the design's.

| Stage | What happens | Recorded as |
|---|---|---|
| Request | A route (`POST /api/messages`, `/ws/voice` transcript, CLI chat) hands the message to the orchestrator, which queues it behind any running request of the same conversation | `request.started`, a `request` span |
| Planning | Context assembly (summary, task state, last 4 turns in the data envelope); the lean agent sees all enabled tools and picks a route: answer, delegate or hand off | `decision` span (tools exposed, delegation chosen or not, reason) |
| Execution | Tool calls through the execution wrapper; subagent runs; approval-required tools create proposals instead of acting; host data through the companion | `tool_call`, `retrieval`, `subagent`, `external_call`, `handoff` spans |
| Validation | Subagent output against its schema; widgets against the validator and the `schema/` contract; proposals verified after execute; runs checked as started | `approval` spans, verify results |
| Result | One-line reply (first sentence, at most 200 characters, spoken in voice mode), board changes, proposals waiting | `message.done`, `board.updated`, `approval.created` |
| Logging | Summary call, trace closed, one outcome recorded (`answered`, `proposed`, `executed`, `verified`, `rejected`, `failed`, `abandoned`); audit rows for every proposal transition | `summary` span, `request.finished`, `audit_log` |

## Diagram: request and task execution flow

Request flow, the same for every request:

```mermaid
sequenceDiagram
  participant B as Browser
  participant O as Orchestrator
  participant L as Lean agent
  participant W as Execution wrapper
  B->>O: POST /api/messages
  O->>L: query with context envelope
  L->>W: tool call
  W-->>L: enveloped result or proposal id
  L-->>O: final text and widgets
  O-->>B: message.done, board.updated
  O->>O: summary call, request.finished
```

Approval, case 1: a container-only action (D26), approved in the dashboard.

```mermaid
sequenceDiagram
  participant B as Browser
  participant A as Approval service
  B->>A: approve with args_sha256 and CSRF token
  A->>A: compare-and-set pending to executing
  A->>A: execute stored args, then verify
  A-->>B: approval.updated (executed, verified)
```

Approval, case 2: a host action (D26), confirmed only on the companion page.

```mermaid
sequenceDiagram
  participant B as Browser
  participant A as Approval service
  participant P as Companion page
  participant H as Companion
  A->>H: proposal_register(op, args)
  H-->>A: proposal id and hash
  A-->>B: approval.created with a confirm link
  B->>P: owner opens the link
  P->>H: owner confirms (own login, CSRF, Origin)
  H->>H: compare-and-set pending to executing, execute stored args, verify
  H-->>A: status read via proposal_status(id)
  A-->>B: approval.updated
```

## Task types

| Type | Mechanism | Example | Layer |
|---|---|---|---|
| Simple | one request, one or two read tool calls, one reply | "What did we decide about the project-a ports?" | L7 |
| Multi-step within a request | up to 12 model turns (`max_turns`), tool calls in sequence, optional one delegation | "What should I focus on today?" | L9 |
| Multi-step across requests | proposals and run rows hold state; each next step is the owner's request or click; task state shows what is open | capture a decision, approve it, then ask for the next step | L6 onward |
| Long-running | a full-setup run (`ask` up to 600 s as an asyncio task in the companion; `task` as a `claude --bg` session with a 60 min no-Stop timeout, D22) | "Add the missing retry test in repo-a" | L10 |
| Background | asyncio tasks in the backend process: the summary call, `retention_task` (hourly), adapter refresh and health probes, run reconciliation, the companion's session polling; research jobs from L18 | trace purge | L4 onward |
| Scheduled | none in the MVP. From L19: scheduled read-only runs whose results wait on the board and whose changes are proposals; a SQLite step table with APScheduler before any external engine (ADR-17) | morning brief | L19 |
| Failed | see the failure table below; write tools never retry automatically; a failed execute stays `failed` with its error shown | adapter down, plan limit | all |
| Approval-required | the approval pipeline below | vault write, handoff, message send | L6 onward |

Unattended writes are not allowed. D9 says settings never loosen approval. Allowing one would need a new owner decision that reverses D9 for a named capability, an ADR, a record of at least 50 consecutive approvals of that capability without edits, a dry-run period, and an undo path for every write.

## Approval-required tasks

Owner sequence (design section 22): Read, Analyze, Suggest, Draft, Request approval, Execute, Verify, Record.

| Step | Who | What |
|---|---|---|
| Read | tools with risk `read` | gather facts |
| Analyze, Suggest | model | text and widgets |
| Draft | tools with risk `draft` | build the exact payload (note text, brief, comment) and store it in Friday's own tables; no side effect outside Friday |
| Request approval | the execution wrapper for any `approval=required` tool | validate input, call `preview`, store an immutable proposal, register host actions with the companion; return "Proposal P12 created: <summary>. Waiting for the owner." |
| Execute | the container's approval service for container-only actions; the companion for host actions | after the owner's approval, one compare-and-set `pending -> executing`, then `execute(args)` with the stored arguments; no model involved |
| Verify | the same executor | `verify(args, result)` re-reads the target |
| Record | approval service and companion | audit rows on both sides, task state, a conversation event the model reads on the next turn |

Proposal rules (ADR-9): immutable once created; expires after 24 h; statuses `pending`, `rejected`, `expired`, `executing`, `executed`, `verified`, `failed`, changed only along these transitions: `pending -> executing -> executed -> verified`, `executing -> failed`, `executed -> failed`, `pending -> rejected`, `pending -> expired` (there is no direct `executing -> verified`; ADR-021, Proposed, adds `executing -> unknown` at startup); the approve action carries the `args_sha256` shown in the preview; execution starts only through `UPDATE proposals SET status='executing' WHERE id=? AND status='pending' AND args_sha256=? AND expires_at > now`, so a double click executes at most once; expired and rejected proposals are never retried; approve-and-edit is out of the MVP (reject with a note, which returns to the conversation).

Where approval happens (D19, D26): container-only proposals (the L6 demo write, board-level actions) in the dashboard's Approvals view; every host action (vault write, handoff start or continue, cancel, message send, permission deny, later claude-mem saves and provider writes) on the companion's confirm page.

Worked example, a vault decision note (J3, S5):

1. `knowledge_search` on the title (duplicate check).
2. Draft from the vault template; full text stored in the proposal.
3. Class check: `is-work` on the target; a work-class conversation targeting a non-Work folder is refused with the reason.
4. Secret scan at proposal time with `vault_git.py scan-text`; a finding blocks the proposal.
5. Preview: target path, folder (Personal or Work), data class, full text, scan result.
6. The owner confirms on the companion page.
7. The companion writes a fresh staging file inside the script's staging folder and calls `vault_git.py write-note --new <PATH> --from <STAGING>` once (A8).
8. Verify: re-read the note, compare frontmatter `id` and body.
9. `vault_git.py index` for a decision or lesson (D16).
10. Audit: in the container created, approved, executed, verified (4 rows); in the companion one execution row.

Permission decisions are not proposals: a permission decision answers another program's pending question within its hold time, has no execute or verify step, defaults to no answer on silence, and in the MVP can only deny (D14). Both use the human-only rule, a binding hash, CSRF and the audit log.

## Handoff runs

Run row fields and statuses are in [data.md](data.md). Lifecycle (Design call in the design):

| Event | `ask` run (SDK in the companion) | `task` run (`claude --bg`) |
|---|---|---|
| Start | after the owner's confirm; `verify` checks the SDK init message | after the owner's confirm; `verify` checks the session appears in `claude agents --json` |
| Done | when the SDK result message arrives | at the first Stop event after start; the companion reads `claude logs <id>` (format unverified, A17) and the container stores the redacted last 4,000 characters; afterwards state comes only from `claude agents --json` |
| No hooks | not applicable | polling `claude agents --json` every 5 s while active; done when the session turns `idle` or `done` |
| Timeout | 600 s | 60 min with no Stop (D22): marked `timed_out`, the board offers Cancel; Friday does not stop it on its own |
| Cancel | | Sessions view control; after the owner's confirm the companion runs `claude stop <id>` and marks it `cancelled` (A26; fallback `cancel_requested`, owner stops it in his terminal) |
| Restart | in-flight SDK runs marked `failed` with the reason `restarted` | reconciled against `claude agents --json --all` and `claude logs` |
| Finish reply | server posts a fixed one-line reply ("Run R7 in repo-a finished: done") and draws the `claude_run` widget; no lean query runs unprompted | same |

Limits: at most 2 Friday-started full-setup runs at a time; one handoff per lean request; no handoff once a run result is in the request's context.

## Persistence and resume

| State | Where it persists | What happens on restart |
|---|---|---|
| Queued or running lean request | in memory | lost; the owner re-asks. The design names no recovery step for its open trace; ADR-021 (Proposed) closes open traces at startup with trace status `error` and request outcome `failed`, reason `restarted` in the trace attributes |
| Conversation, summary, turns, task state | SQLite | kept; the next request continues from them |
| Proposals | SQLite (container) and the companion's own SQLite for host actions | kept; `pending` proposals stay approvable until they expire. The design does not specify recovery of a proposal left `executing` by a crash; ADR-021 (Proposed) runs its `verify` at startup and records `verified`, `failed` or `unknown`, never a re-execute; host-action proposals are verified only by the companion at its own startup |
| Runs | run rows | `ask` runs in flight become `failed` with the reason `restarted`; `task` runs are reconciled from `claude agents --json --all` and `claude logs` |
| Events | in-process bus, not persisted (ADR-16) | lost; clients reload state with `GET /api/state`, and the startup reconcile rebuilds what rows imply |
| Board | SQLite | a reload shows the same board |
| Pending permission requests | companion memory only | lost; the helper prints nothing and the terminal prompt stays |
| Research jobs (L18) | `research_jobs` rows | not specified by the design; decided when L18 starts |

Trigger for a durable queue (ADR-16): automation (L19) needs events that survive restarts, or a second process consumes them.

## Failure handling

| Failure | Handling |
|---|---|
| Tool error (adapter down) | one-line error result; the model may answer from other sources and must say what is missing; the adapter is marked degraded |
| Tool timeout | per-tool timeout from the manifest (default 10 s); read tools retry once with jittered backoff; write tools never retry automatically |
| Model transient error | one retry, traced: the CLI's own, with `CLAUDE_CODE_MAX_RETRIES` set to 1, replacing Friday's earlier "one retry after 2 s" so the two do not multiply (ADR-025) |
| Provider failure | the runtime reports one fixed kind (`plan_limit`, `login_expired`, `overloaded`, `unreachable`, `model_missing`, or `ContextTooLong`; ADR-025), so the page and the trace can tell them apart. In L4 the kind is recorded in the trace and sent as the `code` of the existing `error` frame ([api.md](api.md)); per-request failure fields stay with P30 |
| Plan rolling limit reached | no retry; the page shows "Claude plan limit reached", with the reset time only if L3 finds the CLI reports one (unverified); no automatic switch to an API key |
| Login expired | the request fails with "run `claude auth status --text`"; health reports the same |
| Request wall clock | 120 s; the page shows partial output and the trace is closed as `timeout`; if no output had arrived, the orchestrator also records the kind `unreachable` (ADR-025) |
| `max_turns` hit | return what exists, flagged in the trace |
| Subagent invalid output or timeout | one retry with the validator's error; then the main agent continues without it |
| Full-setup run fails or hits its limit | marked `failed` with the reason, reported by the lean agent, never retried automatically |

## Retry on local (L22, P30, planned)

When a Claude request ends with a failure kind (`plan_limit`, `login_expired`, `overloaded`, `unreachable`), and a local model is configured and healthy, the page shows one "Retry on local" button. Friday never switches silently. If Ollama is down or its model is missing, the page says so and does not fall back to Claude; a failed summary keeps the previous one, marked stale.

The button posts to a CSRF-protected route that names the failed request. It is an owner action, so S-N9 (no event starts a model request) still holds; voice and the CLI cannot trigger it. The rules (source: assessment section 6.7):

1. Allowed only for a Claude request that ended with one of the four failure kinds (this includes the 120 s timeout with no output), that is the latest request in its conversation (ignoring its own failed retries), with nothing queued or running there. Checked on the click and again when the retry leaves the queue.
2. The new request stores `retry_of`, unique among retries that have not failed. A double click creates one retry, and a failed local attempt can be retried.
3. The original user message is reused, not stored again. Partial text from the failed run is not stored as a turn.
4. The whole request runs locally, including delegation and its summary. The role mapping does not change, so the next request uses the normal provider.
5. Read tools may run again. Widgets from the failed run are closed when the retry succeeds.
6. Proposals from earlier runs of the chain stay as they are. If the retry calls a tool that already created one, the wrapper creates nothing and returns the existing id with its real status (ADR-009 amendment). For `pending`, `executing`, `executed` and `verified` the reply states that status. For `failed`, and `unknown` if ADR-021 is accepted, the id is also returned, because the action may have partly happened; the owner checks it and asks again in a new request. For `rejected` and `expired` a new proposal may be created. Argument hashes are not used for this check, because another model words the same draft differently.
7. The limit of one handoff per request, and the rule against handoffs after a run result, count across the chain. The retry's context lists existing proposals as server-written facts.

Accepted limit: if the first run created one of two intended notes, the retry cannot create the second through the same tool, so the owner asks again. If the owner never retries, the failed user message stays in `turns` with its labels and enters context as one of the last 4 turns with a server-written "not answered" marker; the next summary covers it, and a successful retry removes the marker.

A local answer carries a fixed, server-set "local" label on the reply and in Traces (ADR-027). The role picker is a separate L22 feature. It needs P9 (ADR-020), which is undecided, so the retry can be built first.
