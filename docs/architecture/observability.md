# Observability and reliability

Covers request section 11. Every request must be inspectable after the fact (goal G6), and token cost is a first-class metric from L3 (D9 measures before optimizing, principle PR7). No collector and no OTLP export in the MVP.

## Structured logs

- structlog with JSON output to stdout, one line per event, `trace_id` on log lines starts in L4, with request tracing. Standard library loggers (for example uvicorn) are routed through the same formatter; `uvicorn.access` runs at WARNING (L3 plan).
- Never logged: hook bodies, secrets, login tokens, permission request inputs, messaging tokens. Refusals on the companion channel are logged with their code, never the line.
- Level from `FRIDAY_LOG_LEVEL` (default `info`).
- Container logs go to the Docker log driver. Rotation is not specified by the design; ADR-024 (Proposed).

## Tracing

OpenTelemetry-shaped rows in SQLite (`traces`, `spans`, `payloads`, [data.md](data.md)). Span kinds: `request`, `decision`, `model_turn`, `tool_call`, `retrieval`, `subagent`, `approval`, `external_call`, `summary`, `handoff`, `claude_run`, `hook_event`, `permission_decision`. Trigger for OTLP export: wanting a second tool such as Grafana or Jaeger, or running more than one process.

Inspectable per request: the incoming message, the assembled context sizes, the decision span (tools exposed, delegation chosen or not, with the reason), each model turn's usage, each tool call (input, trimmed output, size, latency, error, retry), subagent spans with their own usage, the summary call, the final response, board changes, proposals. Each full-setup run has its own trace, linked to the span of the request that proposed it. From L22 a request answered by a local model is marked with a fixed, server-set "local" label in Traces (ADR-027).

## Metrics

Captured per request, per model turn (only if A2 holds), per agent and per tool call: input, output, cache read and cache write tokens; model (the full `provider:model` value, ADR-026); `total_cost_usd` (an API-equivalent estimate computed by the SDK; on the subscription nothing is billed, so it is a comparison figure; null, never 0, when a provider reports no cost or cache figure); time to first token and total latency; tool result characters and estimated tokens; retrieval layer reached; tools exposed versus used; retries.

Also tracked: errors by kind; approvals (created, approved, rejected, expired, time to decide); external failures by adapter; schema tokens exposed per request; full-setup runs by mode and status with duration and usage where available; permission requests (denied in Friday, answered in the terminal, unanswered); hook messages rejected (bad secret, unknown session, rate limit).

Definitions: input tokens are `input_tokens + cache_creation_input_tokens + cache_read_input_tokens`. The request total is the main loop, every subagent and the summary call. The baseline is the input tokens of an empty request, measured in L4. The typical request is the median request total above baseline over the eval set.

Workflow outcomes (`core/outcomes.py`, L6): each request ends with one of `answered`, `proposed`, `executed`, `verified`, `rejected`, `failed`, `abandoned`; a proposal's or run's later outcome updates the request that created it. Per capability: outcome counts, approval rate, verify pass rate, time to final outcome, tokens per verified outcome.

Cost views: `v_cost_by_capability`, `v_cost_by_tool`, `v_unused_tools` (exposed but never called over 7 days); `friday report cost --since 7d --by capability`; a cost widget (L9). Lean requests and full-setup runs are reported as separate totals, because both draw on the same plan limits.

## Budgets

Set from the L4 baseline and enforced by tests or trace alerts (Design calls in the design):

| Item | Budget | Enforced by |
|---|---|---|
| Main system prompt | 1,500 tokens | unit test (estimate, characters / 3.5) |
| Tool schemas exposed in one request | 2,500 tokens | measured from L6; over budget fires ADR-12's selector trigger |
| Single tool description | 160 characters | registration check |
| Board tool description, MVP packs | 2,000 characters | unit test |
| Subagent prompt / brief | 800 / 1,500 tokens | unit test / runtime check |
| Retrieval per request | 6,000 tokens of tool results by default | runtime trim with a hint |
| Conversation summary / task state | 400 / 300 tokens | runtime trim |
| Local model, largest single turn (L22) | 16,384-token window; 12,748 planned | pre-check before each turn ([memory-and-context.md](memory-and-context.md)) |
| Summary call | 1,500 input tokens | trace alert |
| Typical request above baseline | 12,000 input tokens | eval set; per-request trace alert, not a hard stop |
| Full-setup run | 200,000 input tokens | trace alert |

## Errors, retries, timeouts and rate limits

| Concern | Rule |
|---|---|
| Tool timeout | per tool from the manifest, default 10 s |
| Read tool retry | once, with jittered backoff, only for idempotent tools |
| Write tool retry | never automatic |
| Model transient error | one retry, traced: the CLI's own (`CLAUDE_CODE_MAX_RETRIES` set to 1), replacing Friday's earlier "one retry after 2 s" (ADR-025) |
| Plan limit | no retry, clear message, no automatic switch to an API key |
| Request wall clock | 120 s (`asyncio.timeout`); trace closed as `timeout`; if no output had arrived, the orchestrator also records the kind `unreachable` (ADR-025) |
| Subagent | 60 s, inside the 75 s `delegate` timeout, inside the request limit |
| Summary call | 30 s; on timeout the previous summary stays and is marked stale |
| `ask` run | 600 s |
| `task` run | 60 min without Stop marks it `timed_out` (D22); Friday does not stop it |
| Permission hold | 20 s, hook timeout 25 s (D22) |
| Companion channel | 3 s client timeout; requests older than 30 s refused |
| Adapter degradation | 3 consecutive `unavailable` errors mark it degraded for 60 s |
| Rate limits | companion registrations 30 per hour; hook socket 50 messages per second per session, at most 20 pending permission items; message sends 6 per session per hour; live widget re-runs at most once per widget per minute (L14) |
| Concurrency | one request at a time per conversation; at most 2 Friday-started full-setup runs |
| Event bus overflow | a subscriber whose 1,000-event queue overflows is dropped; WebSocket clients resync from `GET /api/state` |

## Health checks

| Check | Contract |
|---|---|
| `GET /health` | no auth; only `{"status": "ok" or "degraded", "version": "x.y.z"}`; used by the compose healthcheck |
| `GET /api/health` | session required; `status`, `version`, `db`, `sdk_login` (`ok`, `expired`, `unknown`), `sdk_login_checked_at`, `login_expires_at` (or null if unreadable), `companion` (`ok` or `down`), `claude_mem` (from L7), `voice` (from L11), `providers` (from L22: each provider's state, with `degraded` only when a provider that a role uses is down; a local provider configured only for retry shows its own state without degrading Friday) |
| Login probe | `claude auth status --text` at startup and every 10 minutes, never a model call per request |
| SDK startup check | one trivial `query()` with the full isolation options at startup, result cached and traced |
| Companion | `health` and `version` operations; reports its Claude Code CLI version |
| Adapters | each has `health()`, shown on the Modules view |
| Failure posture | a missing credentials file, an expired login or a down companion leaves the server running and reports `degraded` (L3 plan review focus) |

## Alerting

Local only, shown on the board as server-made `alert` widgets and in the top-bar tray with fixed text (S-N5): login expiring within 7 days (if the expiry is readable), adapter or companion degraded, a request over the 12,000-token budget, a full-setup run above 200,000 input tokens, a background run past its 60 min timeout, plan limit reached today, a run that finished or failed, a session waiting for permission, a proposal about to expire. No email, phone push or sound. Browser notifications while the tab is hidden come in L20.

## Agent execution and audit logs

- Agent execution: traces and spans for every lean request, subagent and summary call; run rows and run traces for full-setup runs; the hook-event log of allowlisted fields (7 days).
- Audit: the container's append-only `audit_log` and the companion's own audit (hashes only). Details in [security.md](security.md).
- Inspection surfaces: CLI `friday trace show <id>` and `friday trace list` (L4), the Traces view (L8), cost widgets (L9).

## Reliability posture

- One process, asyncio, SQLite in WAL mode. Durable state lives in rows; the event bus only signals changes, so a lost event loses nothing the startup reconcile cannot rebuild (ADR-16).
- Startup reconcile: background runs against `claude agents --json --all` and `claude logs`; in-flight SDK runs marked `failed` with the reason `restarted`. Recovery of interrupted requests and `executing` proposals: ADR-021 (Proposed).
- When Friday or the companion is down, the owner's Claude Code sessions behave as if Friday did not exist: nothing listens on the hook socket and the helper prints nothing (S22).

## Testing levels (summary)

| Level | Tool | In CI |
|---|---|---|
| Unit, integration, tool, prompt and tool contract, permission and approval, token budgets (static) | pytest, respx, temp dirs | yes |
| Agent (scripted model) | `ScriptedRuntime` | yes |
| Runtime contract | one shared suite (text, streaming, usage, `max_turns`, cancel, each failure kind) run by every runtime: `ScriptedRuntime` and `ClaudeSdkRuntime` over a faked SDK (ADR-025) | yes |
| Companion | pytest in `tests/host`, without Docker | yes |
| UI component | vitest and Testing Library | yes |
| UI and end-to-end | Playwright CLI, headless | yes |
| Security | pytest and Playwright CLI | yes |
| Prompt injection | scripted (S7, S15) and live (S6, S23) | scripted yes; live by hand |
| Contract and bridge contract | `make contract` against real tools and a throwaway repo | no, local only (D8) |
| Regression | eval set of 20 live prompts from L9 | no, by hand before each layer review from L9 |

All fixtures are synthetic (D8). Scenarios S1 to S44 are listed in [implementation-checklist.md](implementation-checklist.md).
