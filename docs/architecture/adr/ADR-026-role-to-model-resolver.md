# ADR-026 Role-to-model resolver

- Status: Accepted (owner decision, 2026-12-15)
- Origin: Proposed change P26, from the [model provider assessment](../../specs/2026-12-15-friday-model-provider-assessment.md) (gap G11, sections 6.4 and 6.5). Accepted by the owner on 2026-12-15.
- Design id: none (new)

## Decision

A resolver turns a role into a model, and each request resolves its roles once.

1. **Roles.** `main`, `summary` and `agent:<name>`. Claude Code handoffs (L10) are not a role: they always run on Claude Code and are not configurable.
2. **Format.** A model value is `provider:model`, split at the first colon, so a model name may itself contain colons (for example `ollama:qwen3.5:4b-q4_K_M`, shown only as a format example). A value with no colon means Claude, so the existing `sonnet` and `haiku` keep working. A value with a colon must start with a known, enabled provider; otherwise it is refused at startup. The resolver returns a `ModelRef` (provider and model) and refuses an unknown or disabled provider. It is a lookup, not a router: it never chooses by content or load.
3. **Sources and order.** Highest first: a retry override for one request, the owner's setting, the environment default (`FRIDAY_MODEL_MAIN`, `FRIDAY_MODEL_SUMMARY`, `AgentSpec.model`). Until L22 only the environment default exists. The retry override arrives with L22 (P30, accepted 2026-12-16); the owner setting needs P9 (ADR-020), which is undecided. A change of environment default needs a restart, and a restart loses queued and running requests (tasks-and-workflows.md).
4. **Defaults.** The mechanism changes no default: `main` and agents stay on `claude:sonnet`, `summary` on `claude:haiku`.
5. **One snapshot per request.** A request resolves all its roles when it leaves the queue and keeps that snapshot to the end. A switch takes effect for the next request that starts.

   | Item | On a switch |
   |---|---|
   | Running request | finishes on its snapshot |
   | Queued requests | use the new mapping when they start |
   | Delegation and summary call of a request | use that request's snapshot |
   | Proposals, handoffs and their results | unaffected; stored arguments execute with no model |
   | Conversation history and its labels | unchanged; the next model reads the same summary, task state and last 4 turns |

6. **ADR-010's bar applies to any pair of models.** A default moves to another model only when the eval shows the same pass rate and under 10 percent difference in widget correctness over 20 runs, whichever provider or model is involved, and only by the owner's decision. An explicit choice by the owner is not automatic routing and does not move a default.
7. **Who changes it.** Only the owner changes the mapping. No tool, voice command or model output can.

This ADR decides no provider other than Claude and no preference storage (P9). A local provider is [ADR-027](ADR-027-native-ollama-runtime.md); the role picker and the retry are P30.

## Context

`AgentSpec.model` and the summary call name Claude models directly (ADR-010, system.md settings). ADR-010's revisit rule names only `haiku` against `sonnet`. Roles must be switchable without touching running work, and the format must exist before L4 writes settings and traces.

## Options

- Keep bare model names and add provider handling when needed
- A resolver with a `provider:model` format and a per-request snapshot
- A router that picks a model per request

## Recommended approach

The resolver with the `provider:model` format and one snapshot per request (accepted).

## Reasoning

A bare name has nowhere to put a provider, and a later change would touch every setting and trace. A snapshot keeps a request's delegation and summary on one model, so a switch never changes work in flight. A router call adds tokens and latency to every request, which is the reason ADR-010 gave for static roles; a lookup keeps that reasoning intact.

## Trade-offs

A fixed format and a role table are one more thing to keep consistent in settings, traces and tests. A switch by environment is not seamless because of the restart. With only Claude available in L4, the resolver has one provider until another is decided.

## When to revisit

A role needs a rule that depends on the request (a router, which ADR-010 rejected), or a third provider needs more than a key in a dictionary.

## Note

The amendment to ADR-010 records how this ADR widens its revisit rule. Stored values are covered by P27 (the full `provider:model` value goes into `traces.model`).
