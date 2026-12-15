# ADR-025 Provider-neutral AgentRuntime contract and the execution wrapper as tool gate

- Status: Accepted (owner decision, 2026-12-15)
- Origin: Proposed change P24, from the [model provider assessment](../../specs/2026-12-15-friday-model-provider-assessment.md) (gaps G1 to G3, sections 6.2, 6.3, 6.7 and 6.8). Accepted by the owner on 2026-12-15.
- Design id: none (new)

## Decision

The `AgentRuntime` boundary in `core/runtime/` becomes a provider-neutral contract, and the execution wrapper becomes the authoritative gate for tool calls.

1. **Contract.** A runtime receives a `RunSpec` (role, resolved model, system prompt, one assembled prompt, tool definitions, `max_turns`) and a `call_tool` callable that is the execution wrapper. It returns a stream of events (`TextDelta`, `TurnUsage`, `Finished` with text, usage and stop reason) and reports `health()`. A missing usage figure is `None`. `Finished` and the failure exceptions carry a retry count, so a CLI retry can be traced. Cancelling the run or closing its event stream ends the run and its subprocess. `RunSpec` and the events are plain serialisable data, with no callbacks inside them. A runtime takes one assembled prompt and never a provider session id, so ADR-011 stays true by construction. If A6 selects the warm client (ADR-011 amendment), L4 adds an opaque conversation cache key to `RunSpec`, which is not a provider session id, and defines what is sent on a cache hit; a miss always works from the full prompt. The code sketch is in the assessment, section 6.2; L4 fixes the final shape.
2. **Failure kinds.** A runtime raises `ProviderUnavailable(kind)` with `kind` one of `plan_limit`, `login_expired`, `overloaded`, `unreachable`, `model_missing`, or `ContextTooLong`. In L4 the orchestrator records the kind in the trace and sends it to the page as the `code` of the existing `error` frame (`plan_limit`, `login_expired`, `overloaded`, `unreachable`, `model_missing`, `context_too_long`); per-request failure fields on `request.finished` stay with P30. The orchestrator owns the 120 s limit: the trace status is `timeout`, and if no output had arrived it also records the kind `unreachable`. For Claude, the mapping from SDK signals to kinds is in the assessment, section 6.7; the signal names were checked against the SDK source, and the mapping itself is checked live in L4.
3. **Authoritative gate.** The orchestrator fixes the request's allowlist before the model runs and binds it into `call_tool`. The wrapper refuses any tool name outside it, whichever runtime called, and records the refusal in the trace. For the Claude runtime, `tools=[]`, the exact `allowed_tools` list and `can_use_tool` stay as extra layers. They are not the gate: `can_use_tool` is not called for tools listed in `allowed_tools`, so it never sees an exposed tool.
4. **Timing.** The wrapper arrives in L6. L4 exposes no tools, so there is no gap before it.
5. **A29 as input.** The result of spike A29 is an input to the L4 contract. If D27 applies, the Claude loop runs on the host through the companion. Whether it is a separate process is P23, and whether an invisible refresh also triggers it is P4 (both Proposed). In either case `ClaudeSdkRuntime` becomes a client of it, `call_tool` still ends at the wrapper in the container, and the orchestrator is unchanged. This is why point 1 requires serialisable data.
6. **Retries.** Lean requests set `CLAUDE_CODE_MAX_RETRIES` to 1 (a Design call; the CLI default is 10, which can use up the 120 s limit before any error reaches the page). That one CLI retry replaces Friday's own "one retry after 2 s", so the two do not multiply.
7. **Tests.** One contract test suite runs against every runtime: `ScriptedRuntime` and `ClaudeSdkRuntime` over a faked SDK.

This ADR does not change D1: the Claude loop stays on the Claude Agent SDK. ADR-027 amends D1 only to add a local model on Friday's own loop. This ADR decides no second runtime, no retry route and no base-URL guard. The second runtime is [ADR-027](ADR-027-native-ollama-runtime.md) and the retry route is P30 (both accepted 2026-12-16); the base-URL guard is P32 (Proposed).

## Context

The lean agent's permission gate is described as three SDK features (agents.md, security.md). A runtime without the SDK has none of them, and the one that looks like a final check, `can_use_tool`, does not see tools that are already allowed. Failures are not classified, so the page and the trace cannot tell a plan limit from an expired login. The contract is cheapest to fix before L4 is written, and it is useful even if no second runtime is ever built.

## Options

- Keep the three SDK gates as the gate and leave failures unclassified
- A neutral contract with the execution wrapper as the one authoritative gate
- Wait for a second provider and design the contract then

## Recommended approach

The neutral contract with the wrapper as the authoritative gate (accepted).

## Reasoning

Approvals already run outside the agent loop (ADR-009) and tools already run through one wrapper, so the gate belongs there: it works for every runtime and is testable without a model. Designing the contract in L4 costs little; changing it after the loop, the traces and the failure messages exist costs a redesign. Serialisable data keeps the D27 fallback open.

## Trade-offs

The wrapper's allowlist check is built in L6, so the gate is tested only from then on; L4 is safe only because it exposes no tools. Two retry layers become one, and the CLI's retry gives up the 2 s pause. The signal-to-kind mapping for plan limit and overload cannot be forced in a test, so it uses recorded shapes until the first real occurrence.

## When to revisit

The SDK documents a gate that sees every tool call, A29 fails and the lean runner needs a different transport (P23), or a second runtime shows that the contract is missing something.

## Note

The Amendment sections of ADR-001 and ADR-009 record how this ADR changes their wording. The documents that apply it are agents.md, security.md, modules.md, tasks-and-workflows.md, observability.md and integrations.md.
