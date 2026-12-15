# ADR-027 Native Ollama runtime with a Friday-owned loop

- Status: Accepted (owner decision, 2026-12-16)
- Origin: Proposed change P28, from the [model provider assessment](../../specs/2026-12-15-friday-model-provider-assessment.md) (section 6.1, option B; sections 6.6, 7 and 8). Accepted by the owner on 2026-12-16 after spike A30, which the owner accepted as a pass on two conditions ([results](../../guides/spike-a30-local-model-results.md)).
- Design id: none (new). **Amends D1**, see below.

## Decision

Friday gets a second runtime, `OllamaRuntime`, behind the `AgentRuntime` contract of [ADR-025](ADR-025-provider-neutral-runtime-contract.md). It is built in layer L22 (after L9, before L10); nothing is built yet.

1. **D1 is amended (2026-12-16).** The Claude loop stays on the Claude Agent SDK, with the subscription login, exactly as D1 and ADR-001 say. A local model runs on Friday's own loop in `OllamaRuntime`. Friday does not point the Claude CLI at Ollama and adds no gateway.
2. **Loop.** `OllamaRuntime` calls Ollama's native `/api/chat` through `httpx` (already in the stack, so no `ollama` package). It sends only the allowed tools, runs the tool loop with `max_turns`, and passes every tool call to `call_tool`, so the wrapper stays the gate (ADR-025). A model can invent a tool name; the wrapper refuses it. The runtime holds no credential and runs no tool itself.
3. **Scope.** Local models serve only Friday's own agents (`main`, `summary`, `agent:<name>`). Claude Code handoffs always stay on Claude Code, and no setting changes that. Every default stays on Claude; a default moves only by ADR-026's bar and the owner's decision.
4. **Context profile.** One small table in code lists each model's capabilities. For the local model the window is 16,384 tokens, always sent as `num_ctx` with `truncate: false` and `shift: false`, so an oversized prompt returns an error instead of being cut silently (confirmed in A30). Before every local turn Friday estimates the prompt (characters divided by 3.5). If it does not fit, it trims tool results first, then old turns; the system prompt and the new message are never trimmed. If it still does not fit, the request ends with "too long for the local model" (`ContextTooLong`). A turn that ends with `done_reason` "length" is shown as cut off, and a tool call in it is never run. Thinking is off by default and never shown or stored. An empty reply that ends with `length` is a failed turn, not an answer. The budget table is in [memory-and-context.md](../memory-and-context.md).
5. **Marker neutralisation.** `OllamaRuntime` neutralises chat-template markers (for example `<|im_start|>`, `<think>`, `<tool_call>`, listed per model) in all content that is not the system prompt: the new user message, the envelope and tool results.
6. **Health.** `/api/health` gets a `providers` list. `status` is `degraded` only when a provider that a role uses is down; a local provider configured only for retry shows its own state without degrading Friday.
7. **Conditions from A30.** The owner accepted A30 as a conditional pass, and both conditions are L22 requirements: Friday preloads the model when the local-models stack starts, and L22 retests the first load after a server start (44.0 s was measured against a 30 s limit; the cause is unknown). The preload may not achieve its purpose, because a `keep_alive` of 5 minutes unloads the model again and nothing yet names what triggers the preload. The L22 plan must name the trigger, choose `keep_alive` deliberately, and test the first real tool request after a server start and after a long idle gap; the values are not chosen here. A first load that is still over 30 s after this work goes back to the owner. `work-historian` and anything that counts stay on Claude unless the phase 4 eval shows otherwise. That eval is the closing step of L22, before any default changes.
8. **Standing defaults.** A local answer carries a fixed, server-set "local" label on the reply and in Traces, and the 120 s limit applies to both providers. Both were presented to the owner on 2026-12-15 without objection.

## Context

The owner wants to keep working when the Claude plan limit is reached, and wants no tight coupling to one provider (tension T1). ADR-001 rejected a raw loop because it needs API billing, which does not apply to a local model. The assessment compared pointing the Claude CLI at another endpoint (option A, unsupported), a native runtime (option B) and a gateway (option C, a new credential-holding service). Spike A30 showed a 4B model fits and answers fast enough on this PC, with weak spots: tool choice at the pass value, wrong counts, and a slow first load.

## Options

- A: the Agent SDK with another base URL (Anthropic does not support it; the CLI keeps the real login and adds its own prompt text)
- B: a native Ollama runtime with a Friday-owned loop
- C: a gateway such as LiteLLM

## Recommended approach

B (accepted).

## Reasoning

B is the only option where Friday controls the context window, overflow and tool format, and where the runtime has no credential to leak. It works when the CLI or login is broken. C adds a service that holds credentials, and A is unsupported.

## Trade-offs

Friday owns a small tool loop and its contract tests. A local model is a fallback for summaries, short answers and single lookups, not a replacement for Claude on multi-step tool use, reasoning or counting. The margin on tool choice is thin. Prompts are retuned and the eval rerun per model.

## When to revisit

Anthropic supports non-Claude backends (then A may be cheaper), three or more HTTP providers need shared keys (then C), the first-load condition cannot be met in L22, or the eval shows the local model fails its role.

## Note

D1, PR1 and ADR-001 carry a dated amendment pointing here. The Ollama service and its profile are in the ADR-018 amendment and [deployment.md](../deployment.md). Retry on local and the role picker are P30.
