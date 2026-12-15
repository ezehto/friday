# Model provider assessment: Claude and Ollama

- Date: 2026-12-15
- Status: assessment and plan. Owner decisions: on 2026-12-15 P24 to P27 were accepted and applied (ADR-025, ADR-026 and dated amendments), P33 was approved and P31 accepted on condition. On 2026-12-16 spike A30 was accepted as a pass on two conditions (not a clean pass; record in `docs/guides/spike-a30-local-model-results.md`), P31 was confirmed, and P28, P29 and P30 were accepted (ADR-027 and notes in D1, PR1, ADR-001 and ADR-018). P28 to P31 are planned layer L22 work, not built. P32 stays Proposed and optional. Section 11 keeps the original wording of each change; the status of each is in `docs/architecture/index.md`, "Proposed changes". Sections 3 to 8 are the original analysis; where a measurement overturned an estimate, a dated note says so.
- Scope: the lean agent, its subagents and the summary call. Claude Code handoffs (L10) are out of scope and stay on Claude.
- Source of truth: `docs/architecture/`. File names below are relative to that folder unless a path is given.
- Labels: **verified** (checked 2026-12-15 against the file or page named), **unverified**, **assumption**, **estimate**, **Design call** (a value chosen here, open to change).

## 1. Summary

The architecture can become provider-agnostic without a redesign. Only `core/runtime/` may import the SDK, Friday owns the conversation memory, tools run through one wrapper and approvals run outside the agent loop. What is missing is small and cheapest to fix before L4 is written: a neutral runtime contract, a permission gate that does not depend on the SDK, a role-to-model mapping, and traces and health that can name a provider.

Main recommendation: keep the Claude Agent SDK for Claude and add a small native Ollama runtime with a Friday-owned tool loop (option B), behind the same `AgentRuntime` contract. Do not point the Claude CLI at Ollama (option A), and do not add a gateway (option C). Design the contract in L4, run a feasibility spike at any time, and build the Ollama runtime after L9.

Limits to expect: this PC (8 GB VRAM, about 5.2 GiB free with the desktop running) should just fit a 4B model with a 16K context (estimate, 8.3). That is a fallback for summaries, short answers and simple lookups. It does not replace Claude for multi-step tool use, reasoning or coding. Every default stays on Claude until the eval set says otherwise.

## 2. Assessment of the current architecture

No backend code exists. Everything below is documentation, except `schema/` and `frontend/`, which are built.

| Already in place | Where | Why it helps |
|---|---|---|
| `AgentRuntime` protocol with `ClaudeSdkRuntime` and `ScriptedRuntime` | integrations.md "Adapter approach"; implementation-checklist.md, L4 | A second provider is a new implementation, not a new design |
| Only `core/runtime/` imports the SDK | mvp-and-future.md "Decide now"; integrations.md "Claude and LLM providers" | Tools, approvals, widgets, memory and modules are already neutral |
| Friday-owned context: summary, task state, last 4 turns | ADR-011; memory-and-context.md "Working memory" | A conversation can change model between requests |
| One execution wrapper that includes an allowlist check | modules.md "The modular core" (`core/registry/execute.py`) | The gate can work for every runtime |
| Out-of-loop proposals executed without a model | ADR-009; tasks-and-workflows.md | Approvals do not depend on which model proposed |
| Flat tool schemas; subagent output validated by Friday with one retry | modules.md "`ToolSpec` fields"; agents.md "Subagent contract" | Suits small models; no provider feature needed |
| Static per-role models | ADR-010; `FRIDAY_MODEL_MAIN`, `FRIDAY_MODEL_SUMMARY` in system.md | Role mapping extends an existing idea |
| Tension T1 names this exact change | index.md "Goals, journeys and tensions" | Cost already stated: new runtime, retuned prompts, eval rerun |

The existing workflows are not touched. Claude Code sessions, runs, hooks and the permission view have no provider setting and stay on Claude. Vault reads and confirmed writes, and claude-mem and `work_state` reads through the companion, do not depend on the model. Beads tracks development of this repo, and the architecture set does not integrate with it.

## 3. Gaps and risks

| # | Gap | Evidence | Severity | Fix |
|---|---|---|---|---|
| G1 | The permission gate is described as three SDK features. A runtime without the SDK has none of them. | agents.md "Lean agent options"; security.md "Tool and agent permissions" | High | Make the wrapper's allowlist check the authoritative gate (6.3). SDK gates stay as extra layers. |
| G2 | `can_use_tool` is not called for tools listed in `allowed_tools`, so it never sees an exposed tool. | SDK source, `types.py` docstring (verified, [Src1]) | Medium | Same fix as G1; correct the "third gate" wording |
| G3 | The A6 fallback (a warm `ClaudeSDKClient`) moves context into Claude's session history, which no other provider can read. | ADR-011 "When to revisit"; agents.md | High | Constrain the fallback (6.5) |
| G4 | If `ANTHROPIC_BASE_URL` is set without a replacement credential, the CLI keeps using the saved claude.ai login for requests to that URL. | Claude Code gateway docs (verified, [Src2]) | Low: this design never sets it | Hardening: `compose_lint` rule and a startup refusal in `ClaudeSdkRuntime` |
| G5 | Ollama drops old messages silently when a prompt is too long, and its default context here is 4K. | Ollama source and docs (verified, [Src3], [Src4]) | High | Always send `num_ctx`, `truncate: false`, `shift: false`; pre-check the size |
| G6 | A retry after partial work can duplicate proposals and widgets. | ADR-009 has no link between requests | High | Retry chain rules (6.7) |
| G7 | `traces.model` would hold a bare model name; `cost_usd` and cache figures assume Claude. | data.md, migration 0001; `cost_usd` is required in `frontend/src/mocks/mock.schema.json` | Medium | Store the full `provider:model` value in `traces.model`; use null, not 0, when a figure does not exist |
| G8 | Health, startup check and login probe are Claude-only. | observability.md "Health checks"; L3 plan Tasks 12 and 13 | Medium | Add a `providers` list; keep `sdk_login` |
| G9 | Budgets are set for a large window. The last 4 turns have no token cap. | observability.md "Budgets"; memory-and-context.md | Medium | A context profile per model (6.6) |
| G10 | `request.finished` carries only `request_id`, so the page cannot learn why a request failed or that a retry is possible. | `schema/frames/server-frame.schema.json` (verified) | Medium | Add fixed failure fields when retry is built |
| G11 | `AgentSpec.model` and the summary name Claude models directly. | agents.md; memory-and-context.md | Low | Resolve models by role |
| G12 | Small local models call tools less reliably. Ollama's Qwen 3.5 tool format has an open bug report with complaints up to September 2026. | issue 14493, open; a related 9b issue was closed in March 2026 [Src5] | High | Spike first (10, phase 0); pin the Ollama version and model digest |
| G13 | Weaker models may follow injected text more often. | assumption, no measurement | Medium | Structural controls hold (8.5); run S6 live on the local model |
| G14 | GPU access from a container is untested on this machine. | `docker` still not available in the WSL distro on 2026-12-15 (verified) | Medium | First step of the spike |

*Result, 2026-12-16 (spike A30):* GPU passthrough from a container works on this machine, so G14 is resolved; the line above records the state on 2026-12-15. See the [A30 results](../guides/spike-a30-local-model-results.md).

## 4. Assumptions, conflicts and missing requirements

### Assumptions

| Assumption | Status | Checked in |
|---|---|---|
| Docker Desktop can pass the GPU to a container on this PC | unverified; supported in general with the WSL 2 backend and a current driver [Src6] | phase 0 |
| A 4B model with 16K context stays fully on the GPU beside the desktop | estimate (8.3) | phase 0 |
| The local model calls Friday's tools reliably enough | unverified | phase 0, then phase 4 |
| A local request fits the 120 s limit, including a cold model load | unverified | phase 0 |
| The SDK lets Friday tell plan limit, expired login, overload and offline apart | signals exist (verified, 6.7); which failure produces which signal is unverified | L4, live check |
| The lean agent runs in the container | unverified until A29; the D27 fallback moves it to the host (6.8) | A29, before the L4 contract is fixed |

### Conflicts

| Conflict | Handling |
|---|---|
| ADR-011's fallback ("context assembly moves to the client's session history") against the goal of switching mid-conversation | P25 |
| **D1 (owner decision)** puts the loop on the Claude Agent SDK. PR1 and ADR-001 repeat it. A Friday-owned loop for Ollama amends D1. ADR-001 rejected a raw loop because it needs API billing, which does not apply to Ollama. | P28: the owner must accept the amendment; Claude keeps the SDK loop |
| **D19 (owner decision)** requires non-root containers. The default user of the Ollama image is unverified. | P29 and P33: non-root is a hard pass in the spike; if it fails, stop and ask the owner |
| mvp-and-future.md excludes "model routing beyond the summary call" from the MVP, while the owner wants selection per role | P26 and P31: the selection exists, the defaults do not change |
| ADR-018 and D19 (everything except the companion in containers) against a native Windows Ollama install | 8.1: the container is the default; native needs an owner decision |
| S10 expects the refusal from `can_use_tool` | P24: the scenario must pass through the wrapper on every runtime |
| "Typical request, 12,000 input tokens" is a total over all model turns, while a context window limits each single turn | 6.6 budgets the largest turn separately |

### Missing requirements (questions for the owner)

1. **Does the Ollama layer come before or after L10?** Default here: directly after L9 (the owner chose this on 2026-12-15; confirmed on 2026-12-16 after spike A30, P31). It delays the bridge, but it gives a fallback for the shared plan limit that the bridge will use more heavily.
2. **Is a slower local answer acceptable?** Default: the 120 s limit stays the same for both providers. *Standing default, presented to the owner on 2026-12-15 without objection (ADR-027).*
3. **Should a local answer be marked?** Default: yes, a fixed "local" label on the reply and in Traces. *Standing default, presented to the owner on 2026-12-15 without objection (ADR-027).*

## 5. Target architecture

```mermaid
flowchart TD
  Req["Request"] --> Orch["Orchestrator: queue, context assembly"]
  Map["Role map: env defaults, owner setting"] --> Res["Resolver: role to provider and model"]
  Orch --> Res
  Res --> RT["AgentRuntime contract"]
  RT --> CR["ClaudeSdkRuntime (client of the lean runner if A29 fails)"]
  RT --> OR["OllamaRuntime (L22)"]
  RT --> SR["ScriptedRuntime (tests)"]
  CR -->|"HTTPS, subscription login"| Claude["Claude"]
  OR -->|"internal network, no credential"| Oll["ollama container"]
  CR -->|"tool call"| Wrap["Execution wrapper: allowlist, approval, envelope"]
  OR -->|"tool call"| Wrap
  Wrap --> Tools["Module tools and proposals"]
  Orch --> DB[("Conversation memory, traces")]
  Bridge["Claude Code bridge (L10)"] -->|"always"| CC["Claude Code on the host"]
```

| Component | Owns | Must not |
|---|---|---|
| Orchestrator | queue, context, the resolved model of each request, retry chain | know provider details |
| Resolver | role to `ModelRef`; refuses an unknown or disabled provider | choose by content or load; it is a lookup, not a router |
| `ClaudeSdkRuntime` | SDK options, isolation, SDK events mapped to neutral events | be used for any other endpoint |
| `OllamaRuntime` | `/api/chat` calls, the tool loop, `max_turns`, context pre-check | hold a credential, run a tool itself |
| Execution wrapper | the permission gate, approvals, labels, envelope, spans | trust a runtime's own filtering |
| `ollama` container | model files and inference | publish a port, reach the internet while serving |

## 6. Provider abstraction and routing

### 6.1 Runtime options

| Criterion | A: Agent SDK with another base URL | B: native Ollama runtime | C: gateway such as LiteLLM |
|---|---|---|---|
| Support | Anthropic does not support routing Claude Code to non-Claude models through any gateway (verified, [Src2]) | Ollama's documented native API | Same statement applies when the SDK is the client |
| Small context | The CLI adds its own prompt text (size with `tools=[]` unverified). Its auto-compact window cannot be set below 100,000 tokens (verified, [Src7]) | Only Friday's own prompt and tools | As A |
| Overflow control | No `truncate` control seen in the compatibility docs (unverified) | `num_ctx`, `truncate`, `shift` per request (verified, [Src3]) | Depends on the gateway |
| Credential leakage | The container holds the real login. One missing variable sends it to the other endpoint | None: the runtime has no credential to send | Adds a service that holds credentials |
| Claude CLI dependence | Remains; a CLI upgrade can break local use | None, so local works when the CLI or login is broken | Remains |
| Maintenance | Little code, but an unsupported path | One small loop and its contract tests | A new service; its PyPI package shipped credential-stealing releases in March 2026 [Src8] |

**Decision: B.** The evidence against A is enough to choose without a spike. The spike in phase 0 decides whether a local model on this PC is useful at all.

- **A** becomes preferable only if Anthropic supports non-Claude backends. It would then need an empty config directory without the credentials file and an explicit `ANTHROPIC_AUTH_TOKEN`.
- **C** becomes preferable only with three or more HTTP providers that need shared keys or budgets.
- Use `httpx`, which is already in the stack, for `/api/chat`. The `ollama` Python package adds a dependency for one endpoint.

### 6.2 Contract (designed in L4)

```python
@dataclass(frozen=True)
class ModelRef:
    provider: str            # "claude", "ollama"
    model: str               # "sonnet", "qwen3.5:4b-q4_K_M"

@dataclass(frozen=True)
class RunSpec:
    role: str                # "main", "summary", "agent:work-historian"
    model: ModelRef
    system_prompt: str
    prompt: str              # the assembled envelope plus the message
    tools: tuple[ToolDef, ...]      # name, description, JSON schema
    max_turns: int

ToolCaller = Callable[[str, dict[str, Any]], Awaitable[str]]   # the execution wrapper

class AgentRuntime(Protocol):
    def run(self, spec: RunSpec, call_tool: ToolCaller) -> AsyncIterator[RunEvent]: ...
    async def health(self) -> ProviderHealth: ...
```

- `RunEvent` is one of `TextDelta`, `TurnUsage` and `Finished(text, usage, stop_reason, retries)`. Tool spans come from the wrapper, so they need no runtime event. A missing usage figure is `None`.
- Failures raise `ProviderUnavailable(kind)`, with `kind` in `plan_limit`, `login_expired`, `overloaded`, `unreachable`, `model_missing`; or `ContextTooLong`. Each failure carries the retry count, so a CLI retry can be traced (ADR-025 adds this to the sketch above). Cancelling or closing the stream ends the run and its subprocess.
- `run` takes one assembled prompt, never a provider session id. This keeps ADR-011 true by construction.
- A third provider later means one more class and one more key in a dictionary. No plugin system, registry or capability negotiation is built now.

### 6.3 Where the permission gate lives

The orchestrator fixes the request's allowlist before the model runs and binds it into `call_tool`. The wrapper refuses any name outside it, whichever runtime called, and records the refusal in the trace.

- `ClaudeSdkRuntime` keeps `tools=[]`, the exact `allowed_tools` list and `can_use_tool` as defence in depth.
- `OllamaRuntime` sends only allowed tools. A model can still invent a name, and the wrapper refuses it.
- The wrapper arrives in L6. L4 exposes no tools, so there is no gap before it.

### 6.4 Configuration and role mapping

| Key | Default | Meaning |
|---|---|---|
| `FRIDAY_MODEL_MAIN` | `sonnet` | existing key; a value with no colon means Claude |
| `FRIDAY_MODEL_SUMMARY` | `haiku` | existing key |
| `AgentSpec.model` | `sonnet` | existing field, same format; the owner can override it per agent |
| `FRIDAY_OLLAMA_URL` | empty | empty means the local provider does not exist: no health row, no picker, no retry button |
| `FRIDAY_MODEL_LOCAL` | empty | the model "retry on local" uses |

- Format: `provider:model`, split at the first colon, for example `ollama:qwen3.5:4b-q4_K_M`. A value with no colon means Claude; a value with a colon must start with a known, enabled provider, otherwise it is refused at startup.
- Order: retry override for one request, then the owner's setting, then the environment default.
- The UI setting is a role table in the `core` row of `module_settings`. That row depends on P9 (ADR-020).
- Changing a role by environment needs a restart, and a restart loses queued and running requests (tasks-and-workflows.md). Only the UI setting switches without disruption.
- Only the owner changes the mapping, through a CSRF-protected route with an audit row (P19). No tool, voice command or model output can change it.

Initial mapping:

| Role | Default | Local candidate | Condition for changing the default |
|---|---|---|---|
| `summary` | `claude:haiku` | yes, first candidate | eval (phase 4) |
| `main` | `claude:sonnet` | retry and manual choice only | eval; not expected to pass on 8 GB (assumption) |
| `agent:work-historian` | `claude:sonnet` | possible | eval; large reads strain a 16K window |
| Handoffs (L10) | Claude Code | never | owner decision, not configurable |

**Is ADR-010 respected?** Yes, if three things stay separate. The mechanism changes no default. A default moves to another model only when the eval meets ADR-010's bar (same pass rate, under 10 percent difference in widget correctness, over 20 runs). A manual choice or a retry is the owner's explicit act, not automatic routing, and the picker shows "not evaluated" beside a mapping with no recorded result. ADR-010's text names only `haiku` against `sonnet`, so it needs the small amendment in P26.

### 6.5 Switching semantics

A switch takes effect for the next request that starts. Each request resolves all its roles once, when it leaves the queue, and keeps that snapshot to the end.

| Item | What happens on a switch |
|---|---|
| Running request | finishes on its snapshot |
| Queued requests | use the new mapping when they start |
| Delegation and summary call of a request | use that request's snapshot; the next request waits for the summary, as today |
| Proposals, handoffs and their results | unaffected; stored arguments execute with no model, results arrive as events |
| Conversation history and its class and trust labels | unchanged: the next model reads the same summary, task state and last 4 turns |

**What the A6 fallback must preserve.** If L4 measures over 1.5 s and adopts a warm client, all of these must hold. If they cannot, accept the slower start.

1. Friday still writes every turn, summary, task-state row and label to SQLite. SQLite stays the source of truth.
2. The warm client is a disposable cache. Closing it at any moment loses nothing.
3. A switch away from Claude closes the client. A switch back seeds a new one from SQLite alone, so turns answered locally are included. A changed allowlist or prompt also rebuilds it, because its options are fixed.

### 6.6 Capabilities and context per model

One small table in code, checked by the contract tests. Friday does not probe models at run time, except to confirm that the configured model is installed.

| Capability | Fallback when missing or weak |
|---|---|
| Tools | required for `main` and agents; a model without them is allowed only for `summary` |
| Structured output | Friday validates with Pydantic and retries once, for every provider |
| Thinking | off; never shown or stored as reply text |

| Budget for the largest single turn | Claude | Local, 16,384 window (Design call) |
|---|---|---|
| System prompt | 1,500 | 1,500 |
| Tool schemas | 2,500 | 2,500 |
| Summary and task state | 700 | 700 |
| Last 4 turns | no cap today | 1,500, oldest trimmed first |
| New message | no cap today | 500 expected |
| Tool results | 6,000 | 4,000 |
| Reserved output, including any thinking | provider default | 2,048 (`num_predict`) |
| Total | | 12,748, leaving 3,636 for intermediate turns and estimate error |

The existing estimate (characters / 3.5) runs before every local turn. If the prompt does not fit, Friday trims tool results first, then old turns. If it still does not fit, the request ends with "too long for the local model". The system prompt and the new message are never trimmed. A turn that ends with `done_reason` "length" is an incomplete reply: it is shown as cut off, and a tool call in it is never run. Ollama advises at least 64K for agents [Src4], so 16K is a deliberate compromise that works only because Friday's prompts are small.

### 6.7 Failure behaviour and "retry on local"

| Situation | Behaviour |
|---|---|
| Claude plan limit, expired login, overload or server error, or unreachable | the error is shown; if a local model is configured and healthy, one "Retry on local" button appears |
| Ollama down or model missing | a clear message; no automatic switch to Claude. A failed summary keeps the previous one, marked stale, as today |

How Claude failures map to kinds (signal names verified in the SDK's `types.py` [Src1]; the mapping is checked live in L4):

| Kind | SDK signal |
|---|---|
| `plan_limit` | `RateLimitEvent` with status `rejected` (`resets_at` gives the reset time), or `AssistantMessage.error` = `rate_limit` |
| `login_expired` | `AssistantMessage.error` = `authentication_failed` |
| `overloaded` | `AssistantMessage.error` = `server_error`, or `ResultMessage.api_error_status` 529 or another 5xx |
| `unreachable` | a connection error from the CLI, or the 120 s limit reached with no output from Claude |

The CLI retries failed requests up to 10 times by default, set by `CLAUDE_CODE_MAX_RETRIES` (verified, [Src11]). That can use up the 120 s before any error reaches the page. Lean requests set it to 1 (Design call), and that retry replaces Friday's own "one retry after 2 s", so the two do not multiply.

The button posts to a CSRF-protected route that names the failed request. It is an owner action, so S-N9 (no event starts a model request) still holds. Voice and the CLI cannot trigger it. Retry rules:

1. Allowed only for a Claude request that ended with one of the four failure kinds (this includes the 120 s timeout with no output), that is the latest request in its conversation (ignoring its own failed retries), with nothing queued or running there. Checked on the click and again when the retry leaves the queue.
2. The new request stores `retry_of`, unique among retries that have not failed. A double click creates one retry, and a failed local attempt can be retried.
3. The original user message is reused, not stored again. Partial text from the failed run is not stored as a turn.
4. The whole request runs locally, including delegation and its summary. The mapping does not change, so the next request uses the normal provider.
5. Read tools may run again, because they have no side effects. Widgets from the failed run are closed when the retry succeeds.
6. **Proposals** from earlier runs of the chain stay as they are. If the retry calls a tool that already created one, the wrapper creates nothing and returns the existing id with its real status. Argument hashes are not enough for this check, because another model words the same draft differently.
   - `pending`, `executing`, `executed`, `verified`: the reply states that status.
   - `failed` (and `unknown`, ADR-021): also returned, because the action may have partly happened. The owner checks it and asks again in a new request.
   - `rejected`, `expired`: a new proposal may be created.
7. The limit of one handoff per request, and the rule against handoffs after a run result, count across the chain. The retry's context lists existing proposals as server-written facts.

Accepted limit: if the first run created one of two intended notes, the retry cannot create the second through the same tool, so the owner asks again.

If the owner never retries, the failed user message stays in `turns` with its labels. Context assembly includes it as one of the last 4 turns with a server-written "not answered" marker, and the next summary covers it like any other turn. A successful retry removes the marker.

### 6.8 If the Claude loop moves to the host (D27, P4, P23)

If A29 fails, the Claude loop runs in a separate host process, the lean runner. The contract must allow for this, so A29's result is an input to it.

- `ClaudeSdkRuntime` becomes a client of that runner. The orchestrator and `OllamaRuntime` do not change.
- `call_tool` still ends at the wrapper in the container. The runner forwards each tool call and gets back only the enveloped result. The transport is open (P23).
- The startup refusal of `ANTHROPIC_BASE_URL` runs in the runner, because `compose_lint` cannot see its environment.
- `RunSpec` and `RunEvent` must therefore be plain serialisable data, with no callbacks inside them.

## 7. Agent compatibility matrix

| Area | Claude (Agent SDK) | Ollama (native `/api/chat`) | Fallback or rule |
|---|---|---|---|
| Tool calling | SDK loop, in-process MCP tools | `tools` in the request, `tool_calls` in the reply, Friday runs the loop (verified, [Src4]) | invalid arguments return the validator's error to the model; `max_turns` 12 bounds it; the runtime maps `mcp__friday__<name>` and plain names to one form |
| Structured output (subagents) | Pydantic validation, one retry | same; a final call with `format` and no tools may help | never combine `format` with tools: reports of a conflict are unverified. `format` was ignored with thinking off until a fix in 0.31.2 (issue 14645, closed 2026-07-07 [Src5]); retest in the spike |
| Streaming | partial messages | newline-delimited chunks | same `TextDelta` event |
| Thinking | provider default | `think` true or false per request | off for `summary`; spike decides for `main` |
| Context window | large | 16,384, set by Friday | profile and pre-check (6.6) |
| Overflow | SDK error | HTTP 400 when truncation is off (verified in source, [Src3]) | `ContextTooLong`, clear message |
| Memory: conversation, vault, claude-mem | Friday's SQLite; tools through the wrapper | same | identical, including labels and envelope |
| Delegation | nested `query()` (A1, unverified) | a second `run()`; turns are separate HTTP calls, so it does not need A1 | depth 1, same timeouts |
| Handoff proposals | yes | yes, same proposal and confirm | the run itself is always Claude Code |
| Usage | tokens, cache, estimated cost | `prompt_eval_count`, `eval_count` (verified, [Src4]) | cost and cache null |
| Parallel requests | several conversations | one at a time by default [Src4] | others wait; the wait counts toward their limit |

## 8. Ollama integration and recommended models

### 8.1 Deployment

| Option | For | Against |
|---|---|---|
| **Compose service with GPU (recommended)** | follows D19; no published port; version pinned by digest; private network | GPU passthrough untested here; non-root use of the image needs checking |
| Native install on Windows or in WSL | simplest GPU access | breaks the container rule; must listen beyond loopback to be reached, and the API has no login; A25 expects host loopback to be unreachable; updated by hand |

If GPU passthrough fails, stop and ask the owner. A CPU-only container is not a useful default for an interactive assistant (assumption).

Service rules:

- In a compose profile, for example `local-models`. Without the profile nothing is started, and `friday` has no `depends_on` for it, so Claude-only use never needs Ollama.
- No `ports` entry. Attached only to an internal network shared with `friday`, with no internet route.
- `OLLAMA_NO_CLOUD=1`, so a local model name can never reach Ollama's cloud [Src4].
- A GPU reservation in compose [Src6]. Non-root (D19, required), `cap_drop: [ALL]`, `no-new-privileges`.
- Models on a named volume, pulled by an explicit `make` target in a one-off container that does have internet access. Friday never pulls a model by itself.
- Image digest and model digest recorded in the runbook. An upgrade reruns the contract tests and the local eval.

### 8.2 Runtime settings

| Setting | Value (Design call) | Reason |
|---|---|---|
| `num_ctx` | 16,384 for every role | the value is fixed when a model loads, so different values cause reloads |
| `OLLAMA_NUM_PARALLEL` | 1 (the default) | more slots need more memory |
| `OLLAMA_MAX_LOADED_MODELS` | 1 (default is 3 per GPU) | two models do not fit |
| `OLLAMA_MAX_QUEUE` | 8 (default 512) | one user; fail early instead of waiting |
| `keep_alive` | 5 minutes (the default) | gives VRAM back to the desktop. A cold load then counts against the 30 s summary limit: if the spike misses 25 s, Friday preloads the model when a request starts |
| KV cache type | `f16` (the default) | 16K fits without it; quantizing is global and its effect here is unmeasured |
| Memory limit | about 8 GB of the 15 GB visible to WSL2 | leaves room for `friday` and voice (estimate) |

*Result, 2026-12-16 (spike A30):* a cold summary after an unload took p50 8.7 s (max 9.0 s), inside the 25 s limit, so preload at request start was not needed for that case. The first load after a server start took 44.0 s on a very short prompt, over the 30 s limit. The owner accepted A30 on the condition that Friday preloads the model when the local-models stack starts, and that L22 retests that first load. The estimate above is kept as written.

**Contention with voice.** Moonshine and Kokoro run on CPU. A model fully on the GPU should leave most of the CPU free, while one that spills to the CPU competes with voice directly. The acceptance rule is therefore "100% GPU" in `ollama ps`. L11's benchmark should include one run with the local model active.

### 8.3 Memory arithmetic (estimates)

Qwen 3.5 4B and 9B both have 32 layers, of which 8 use full attention, with 4 key-value heads of dimension 256 (verified, [Src9]).

- KV cache per token: 8 layers x 4 heads x 256 x 2 (key and value) x 2 bytes = 32 KiB. So 16K = 0.5 GiB, 32K = 1.0 GiB, 64K = 2.0 GiB.
- Overhead for compute buffers and the fixed state of the other layers: assumed 0.5 to 1.0 GiB. Free VRAM with the desktop running: about 5.2 GiB (5,316 MiB measured 2026-12-15; it varies). Use the explicit `-q4_K_M` tag: the plain `4b` tag is listed from 3.3 to 4.0 GB.

| Model (Q4) | Weights [Src10] | 16K total | 32K total | 64K total | Fits in 5.2 GiB |
|---|---|---|---|---|---|
| `qwen3.5:4b-q4_K_M` | 3.3 GB = 3.1 GiB | 4.1 to 4.6 | 4.6 to 5.1 | 5.6 to 6.1 | 16K tight; 32K unlikely; 64K no |
| the same, text only | 2.6 GB = 2.4 GiB | 3.4 to 3.9 | 3.9 to 4.4 | 4.9 to 5.4 | 16K yes |
| `gemma4:e2b-it-qat`, text only | 3.3 GB = 3.1 GiB | 3.7 to 4.2 | not needed | not needed | 16K yes |
| `qwen3.5:9b-q4_K_M` | 6.6 GB = 6.1 GiB | 7.1 to 7.6 | 7.6 to 8.1 | 8.6 to 9.1 | no; about 2 GiB or more spills to the CPU |

**The margin is thin.** The 4B tag includes a 676 MB vision projector that Friday does not use [Src10]. When a projector is present, Ollama also keeps its size plus 1 GiB free when it decides how many layers fit (verified in source, [Src3]). Counting that reserve, 16K needs about 5.1 to 5.6 GiB, so some layers may land on the CPU. The first remedy is a text-only build of the same model. With an assumed 1 GiB reserve it needs 4.4 to 4.9 GiB. How to build it, and whether tool calls still parse on a locally created model, is unverified: the spike reruns its tool checks on that build.

*Result, 2026-12-16 (spike A30):* the predicted CPU spill did not happen. The as-shipped `qwen3.5:4b-q4_K_M` ran 100% on the GPU at 16K in 259 of 259 loaded samples, with about 1,156 MiB VRAM free at the lowest reading and a model cost of about 4.2 GiB, so the text-only build was not needed. The estimates above are kept as written; see the [A30 results](../guides/spike-a30-local-model-results.md).

Gemma 4 E2B has 15 layers with their own cache, 3 of them full attention with one head of dimension 512 [Src9], so 16K costs only about 0.1 GiB. As shipped, with its 987 MB projector and the reserve, it needs about 5.6 to 6.1 GiB and does not fit. Only a text-only build is a candidate.

### 8.4 Model picks per role on this hardware

Rankings found on the web conflict and are not used. The vendor's own figures are the only comparison quoted: BFCL-V4 tool calling 50.3 for 4B and 66.1 for 9B; LiveCodeBench v6 55.8 and 65.6 [Src9]. They are self-reported and were not measured through Ollama, at Q4 or with Friday's tools.

| Role | Pick | Is 8 GB enough? |
|---|---|---|
| Summary | `qwen3.5:4b-q4_K_M`, thinking off | Probably. Short input, short output, no tools. |
| General assistant | same model | For single lookups and short answers, as a fallback. Not for long tool chains. |
| Reasoning | same model with thinking on, or stay on Claude | **No.** 9B spills to the CPU and nothing larger fits. Use Claude. |
| Coding questions | same model for short snippets | **No** for anything that matters. Repo work is a Claude Code handoff anyway. |

One model for every role avoids reloads; `qwen2.5-coder:7b` or a separate reasoning model would replace the loaded one on each switch. Second candidate for the spike: a text-only `gemma4:e2b-it-qat`. `qwen4` is listed only as a 35B model at 36 GB or more [Src10], so it is out of reach.

| Hardware step | What changes (estimates) |
|---|---|
| 16 GB VRAM | 9B at Q4 with 64K context (8.6 to 9.1 GiB) beside the desktop. The first step that makes a local main agent worth evaluating. |
| 24 GB VRAM | a 27B model at about 17 GB [Src10] with a moderate context. The first step where local reasoning and coding deserve a test. |

### 8.5 Security

Approvals still hold, because they never depended on the model. Tools are fixed before the model reads content, the wrapper checks every call, writes need the owner's confirm of the exact arguments, and the companion renders its own preview. There is no outbound tool, and with Ollama the request content never leaves the PC.

A weaker model is likely to give more wrong facts and useless proposals, and injected text may shape its answers more often (assumption). Required handling:

- S6 (live injection) must pass 5 of 5 on the local model before the picker and the retry button ship (phase 3). S23 and S27 run on it in L10.
- `OllamaRuntime` neutralises chat-template markers (`<|im_start|>`, `<think>`, `<tool_call>` and the like, listed per model) in all content that is not the system prompt: the new user message, the envelope and tool results. The envelope's own escaping covers only tool results today.
- The Claude credential is never passed to the Ollama client, and a test asserts that its requests carry no `Authorization` header.
- The decision not to restrict providers by data class stands. A class-based rule in the resolver is an optional later item.

## 9. Component-level changes

| Change | Kind | Affected file or ADR | Layer |
|---|---|---|---|
| Neutral contract, with one contract test suite run by every runtime; A29 result as input | Essential | agents.md, integrations.md, observability.md "Testing levels", ADR-001, goal-coverage.md row 13 | L4 |
| Resolver and per-request snapshot; `provider:model` format | Essential | system.md settings, ADR-010 | L4 |
| Limits on the A6 fallback | Essential | ADR-011 | L4, before A6 is decided |
| Classify Claude failures into fixed kinds; `CLAUDE_CODE_MAX_RETRIES` | Essential | tasks-and-workflows.md "Failure handling", observability.md | L4 |
| `provider:model` in `traces.model` and span attributes; null cost and cache | Essential | data.md (meaning only, no new column) | L4 |
| Base-URL guard: `compose_lint` rule and startup refusal in `ClaudeSdkRuntime` | Optional (hardening, cheap) | security.md, deployment.md | L3 or L4 |
| Wrapper allowlist as the authoritative gate | Essential | security.md, modules.md, ADR-009 wording, PR2, S10 | L6 |
| Nullable cost in the trace view | Essential | `frontend/src/mocks/mock.schema.json`, Traces view | L8 |
| `OllamaRuntime`, context profile, pre-check, marker escaping | Essential | D1, PR1, integrations.md, memory-and-context.md, system.md boundary table, api.md interfaces table | L22 |
| `ollama` compose profile, pull target, runbook | Essential | D19, deployment.md, technology.md, ADR-018 note | L22 |
| `providers` list in `/api/health` | Essential | api.md, observability.md | L22 |
| Retry route, `retry_of`, chain rules, failure fields in frames | Essential | api.md, tasks-and-workflows.md, `schema/frames/`, ADR-009 | L22 |
| Role picker in the UI: the owner asked to switch without disruption, and only the UI setting does that | Essential | api.md, ADR-020 (P9) | L22 |
| New layer in the plan documents | Essential | mvp-and-future.md, implementation-checklist.md "What can wait" | before L22 |
| Local prompt variant; tool selector for small windows; KV cache quantization | Optional | `prompts/`, ADR-012, deployment.md | only if the eval or real use shows a need |
| Class-based provider rule | Optional | security.md, D4 | only on an owner decision |

Health rule: `status` is `degraded` only when a provider that a role uses is down. An Ollama that is configured only for retry shows its own state without degrading Friday. The login probe and SDK startup check stay as the L3 plan has them. The fixed text "Claude plan limit reached" and the `plan_limit` core state stay correct, because only Claude has a plan limit.

## 10. Phased plan

### Phase 0: feasibility spike (done 2026-12-16; it needed Docker working in WSL)

Deliverable: a synthetic record in the runbook. No repo code. *Done 2026-12-16: the record is [the A30 results](../guides/spike-a30-local-model-results.md), accepted as a pass on two conditions.*

| Check | Pass (Design call) |
|---|---|
| GPU visible in a container; model fully on the GPU at 16K with the desktop running; first remedy a text-only build | `ollama ps` shows 100% GPU |
| 20 synthetic prompts with about 10 Friday-shaped tools | at least 18 correct tool choices with valid arguments; no call printed as text |
| 10 schema-bound outputs, one retry allowed, with thinking on and off (retest of issue 14645) | 10 of 10 valid |
| 12,000-token prompt | warm time to first token at most 5 s at p50; cold start to first token at most 30 s |
| Multi-turn tool run | at most 60 s at p50; none over 120 s |
| Cold summary: 1,500 input and 400 output tokens | under 25 s; otherwise preload at request start |
| `work-historian`-shaped run with a synthetic large read | under its 60 s limit; otherwise that role stays on Claude |
| Oversized prompt | an error, never a silent cut |
| Image runs as a non-root user (hard pass, D19); writable paths listed for a read-only root | if not non-root, stop and ask the owner |

If the first model fails after the text-only remedy, try the second candidate. **Default if both fail:** build phases 1 and 2 only, leave the Ollama layer unstarted, and revisit on new hardware or a new small model.

### Phase 1: neutral contract (inside L4)

- Input: the A29 result (6.8). Deliverables: contract, resolver, snapshot, failure kinds, full model value in traces. Claude and scripted runtimes only.
- Acceptance: no SDK import outside `core/runtime/` (import test); L4's existing acceptance is unchanged; a conversation alternates between two runtimes and keeps its context; a live check classifies an expired login (empty config directory) and an unreachable provider (network off) correctly. Plan limit and overload cannot be forced, so they use recorded shapes and are confirmed at the first real occurrence.
- Tests: the shared contract suite (text, streaming, usage, `max_turns`, cancel, each failure kind) against `ScriptedRuntime` and a faked SDK; switching tests with two scripted providers.

### Phase 2: gate and display (inside L6 and L8)

- Deliverables: the wrapper as the gate; nullable cost in Traces. Acceptance: S10 passes with the SDK gates disabled in a test; a tool name outside the allowlist is refused and traced; approval tests pass unchanged on a second scripted runtime.

### Phase 3: Ollama runtime (L22, after L9; A30 passed on two conditions, 2026-12-16)

- Deliverables: `OllamaRuntime`, compose profile, pull target, health row, context profile, role picker, retry route and button.
- Acceptance:
  - With the profile off, Friday behaves exactly as before, and no local control is shown. Handoffs ignore the role mapping.
  - The full contract suite passes against a faked Ollama in CI and the real one in `make contract`.
  - A switch applies to the next request. The running request, its delegation and its summary keep their model.
  - A retry after a failed run with one proposal creates no second proposal. A double click creates one retry. A retry is refused when a newer request exists.
  - S6 passes 5 of 5 on the local model. This comes before the picker and the button ship.
  - Requests to Ollama carry no credential. `compose_lint` fails a published port.
- Reviews: code review, plus a security review (a new network peer, untrusted content, a new state-changing route).

### Phase 4: evaluation and defaults

- Deliverables: the 20-prompt eval set per role on both providers, recorded with model digest and Ollama version.
- Acceptance: pass rate, widget correctness, latency and tokens are reported side by side; each role is marked evaluated or not.
- A default changes only where ADR-010's bar is met, and only by the owner's decision. The summary needs its own small check, because the eval set measures it only indirectly.
- L10 acceptance gains two runs on the local model: S23 (live injection through a run excerpt) and S27 (a knowledge question is not handed off).

## 11. Proposed changes for the owner to accept

Status on 2026-12-16 (owner decisions): P24, P25, P26 and P27 accepted and applied (2026-12-15); P33 approved (2026-12-15) and spike A30 accepted as a pass on two conditions, not a clean pass (2026-12-16); P31 accepted on condition (2026-12-15) and confirmed (2026-12-16); P28, P29 and P30 accepted (2026-12-16), as planned L22 work; P32 Proposed and optional. ADR-025, ADR-026 and ADR-027 are written. The P30 role picker still needs P9 (ADR-020), which is undecided. The table below keeps the wording as proposed; the architecture set's `index.md` holds the status of each row. Numbering continues from P23 and ADR-024. Also decided by the owner on 2026-12-15: when Claude is unavailable, offer a one-click "retry on local" and never switch silently; no provider restriction by data class; Ollama support, if built, comes after L9; local models serve only Friday's own agents, and Claude Code handoffs always stay on Claude.

| Id | What | Why | Impact | Affected decisions and documents | Layer / L3 plan task affected |
|---|---|---|---|---|---|
| P24 | Adopt ADR-025: a provider-neutral `AgentRuntime` contract, with the execution wrapper as the authoritative tool gate | the SDK gates do not exist on another runtime, and `can_use_tool` does not see allowed tools | contract shape and failure kinds in L4; `CLAUDE_CODE_MAX_RETRIES` replaces the "one retry after 2 s" rule; S10 and the "three gates" wording change; useful even if no Ollama runtime is built | ADR-001, ADR-009, PR2, T1, D27, P23, agents.md, tasks-and-workflows.md, observability.md, security.md, modules.md | L4, L6; takes the Spike A29 result as input |
| P25 | Constrain the A6 fallback: SQLite stays the source of truth and a warm client is a disposable cache (6.5) | the current fallback would tie a conversation to Claude | may rule out a warm client; a slower start is then accepted | ADR-011, A6, agents.md | L4, before A6 is decided |
| P26 | Adopt ADR-026: role-to-model resolver, `provider:model` format, one snapshot per request; ADR-010's bar applies to any model pair | roles must be switchable without touching running work | settings format only; no default changes | ADR-010, system.md | L4 |
| P27 | Store the full `provider:model` value in `traces.model`; allow null cost and cache figures | traces could not tell providers apart, and a zero cost would mislead | no new column; trace view schema | data.md, observability.md, `frontend/src/mocks/mock.schema.json` | L4, L8; L3 plan Tasks 5 and 12 (`Usage` and the startup check record null for a missing count; a value with no colon means Claude) |
| P28 | Adopt ADR-027: a native Ollama runtime with a Friday-owned loop. **Amends D1**, which puts the loop on the Claude Agent SDK; Claude stays on it | local inference without the Claude CLI | one runtime, one context profile, a `providers` health list | D1, PR1, ADR-001, integrations.md, system.md, api.md, goal-coverage.md row 13 | L22; only if A30 passes |
| P29 | Run Ollama as an optional compose profile: GPU, non-root, no published port, internal network, cloud features off (a note in ADR-018) | keeps D19 and leaves Claude-only use unchanged | one optional service, one volume, one pull target | D19 (non-root is required; a failure goes back to the owner), ADR-018, deployment.md, technology.md | L22; only if A30 passes |
| P30 | Add the role picker and the owner-clicked "Retry on local" with the chain rules in 6.7. **The picker requires P9 (ADR-020)**; the retry does not | switching without disruption or silent fallback, and no duplicate work | one settings row, two routes, a `retry_of` column, failure fields in frames | P9, P19, ADR-009, ADR-020, S-N9, api.md, `schema/frames/` | L22; needs P24, P26, P28, P29 |
| P31 | Add layer L22 "Local models", after L9 and before L10. It is a post-MVP layer by scope, scheduled between Milestones A and B; neither milestone's acceptance depends on it | the owner set the timing | delays L10; needs an exception in "What can wait", which forbids building later layers early | mvp-and-future.md, implementation-checklist.md, index.md labels | L22 |
| P32 | Hardening: refuse `ANTHROPIC_BASE_URL` in `compose_lint` and at `ClaudeSdkRuntime` startup | setting it alone sends the owner's login to another endpoint | one lint rule, one check, two tests | D25, D27, security.md | L3 Task 15 or L4 |
| P33 | Add spike A30 (phase 0) with its pass values and its default | local usefulness on this GPU is unproven | no repo code | D19, implementation-checklist.md assumptions | any time; blocks P28 to P30 |

Order of decisions: P24, P25, P26 and P27 before L4 starts. P33 at any time. P28, P29, P30 and P31 after the spike reports. P32 is optional and cheap now.

## Sources (read 2026-12-15)

| Id | Source |
|---|---|
| Src1 | Agent SDK for Python, `types.py`, `can_use_tool` docstring, `AssistantMessageError`, `RateLimitEvent`, `ResultMessage`: https://github.com/anthropics/claude-agent-sdk-python/blob/main/src/claude_agent_sdk/types.py |
| Src2 | Claude Code, LLM gateways: https://code.claude.com/docs/en/llm-gateway |
| Src3 | Ollama source, `routes.go`, `types.go`, `llama_server.go` (main branch, not a pinned release): https://github.com/ollama/ollama |
| Src4 | Ollama docs: https://docs.ollama.com/context-length, https://docs.ollama.com/faq, https://docs.ollama.com/api/chat, https://docs.ollama.com/capabilities/tool-calling |
| Src5 | Ollama issues at https://github.com/ollama/ollama/issues/: 14493 (open), 14745 (closed 2026-03-27), 14645 (closed 2026-07-07) |
| Src6 | Docker Desktop GPU support: https://docs.docker.com/desktop/features/gpu/ and Compose GPU syntax: https://docs.docker.com/compose/how-tos/gpu-support/ |
| Src7 | Claude Code, connect to a gateway (troubleshooting table): https://code.claude.com/docs/en/llm-gateway-connect |
| Src8 | LiteLLM security update, March 2026: https://docs.litellm.ai/blog/security-update-march-2026 (search summary read, not the full page) |
| Src9 | Model configs: https://huggingface.co/Qwen/Qwen3.5-4B and https://huggingface.co/Qwen/Qwen3.5-9B (`config.json`, model card); https://huggingface.co/google/gemma-4-E2B-it (`config.json`) |
| Src10 | Ollama library: https://ollama.com/library/qwen3.5, https://ollama.com/library/qwen3.5/tags, https://ollama.com/library/gemma4/tags, https://ollama.com/library/qwen4 |
| Src11 | Claude Code environment variables: https://code.claude.com/docs/en/env-vars |
