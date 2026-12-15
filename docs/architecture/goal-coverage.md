# Coverage of the original scope

Audience: the owner and anyone checking that this set still answers what he first asked for. This file maps each of the 28 sections of the owner's original scope (`docs/specs/ai-goal-prompt.md`, kept unchanged) to the place in this set that answers it, and says where a later decision changed or deferred it.

Sources: the scope itself, the design's Appendix A (`docs/specs/2026-11-20-friday-design.md`, historical) as a lead, and the files linked below. Ids (D, ADR, T, L) are defined in [index.md](index.md) and [adr/README.md](adr/README.md). The section numbers here are those of the scope. They are not the "request section N" numbers cited in the other files, which refer to the 19-section architecture brief, not stored in the repo (see the labels table in [index.md](index.md)).

## Status values

| Status | Meaning |
|---|---|
| Aligned | the set does what the section asks |
| Aligned with change | the set meets the intent, and an owner decision changed the form (the last column names it) |
| Deferred | a layer after the MVP delivers it; a row with a deferred part says which part and which layer |

## Coverage

| § | Topic | Status | Where in the set | Decision |
|---|---|---|---|---|
| 1 | Core vision | Aligned; email (L17), Jira (L14) and week planning (L16) Deferred | [system.md](system.md), "What Friday is"; [integrations.md](integrations.md), "Email (post-MVP, L17)", "Jira (post-MVP, L14)", "Calendar (post-MVP, L16)" | D3, D5 |
| 2 | Friday as the main agent | Aligned with change: the ten named agents are mapped to the cheapest mechanism, and most are module tools, not subagents | [agents.md](agents.md), "Direct versus delegate versus hand off", "Candidate specialist agents" | D12, ADR-013 |
| 3 | Modular architecture | Aligned; automation and the workflow engine Deferred (L19) | [modules.md](modules.md), "The modular core", "Manifest contract"; [mvp-and-future.md](mvp-and-future.md), "Post-MVP layers" | ADR-005, ADR-016, ADR-017 |
| 4 | Existing Claude workflow | Aligned with change: the vault, claude-mem and Claude Code are siblings under Friday, not a stack; documentation maintenance and conflict detection Deferred (L13) | [memory-and-context.md](memory-and-context.md), "Integration with the Obsidian vault", "Integration with claude-mem", "Stale, conflicting and duplicate information", "Linking (L13)"; [integrations.md](integrations.md), "Development lifecycle" | D2 |
| 5 | Source of truth | Aligned with change: the career roadmap's source is the career-roadmap repo, read only | [memory-and-context.md](memory-and-context.md), "Where each kind of information belongs"; [data.md](data.md), "Source of truth per data kind"; [modules.md](modules.md), "career (MVP, L9)" | D6, T3 |
| 6 | Token efficiency | Aligned with change: all enabled tools are exposed and the cost is measured; the per-request tool selector waits for its trigger | [memory-and-context.md](memory-and-context.md), "Working memory"; [observability.md](observability.md), "Budgets"; [adr/ADR-010-model-routing.md](adr/ADR-010-model-routing.md); [adr/ADR-011-conversation-context-ownership.md](adr/ADR-011-conversation-context-ownership.md); [adr/ADR-012-tool-exposure.md](adr/ADR-012-tool-exposure.md) | D9, ADR-010, ADR-011, ADR-012 |
| 7 | Voice | Aligned with change: push-to-talk with free local speech-to-text and text-to-speech only; conversational voice Deferred (L21) | [system.md](system.md), "Voice interface"; [api.md](api.md), "`/ws/voice`"; [adr/ADR-008-voice-stack.md](adr/ADR-008-voice-stack.md); [mvp-and-future.md](mvp-and-future.md), "Post-MVP layers" | D5, D10, ADR-008 |
| 8 | Dashboard | Aligned; calendar in the daily plan (L16) and the Jira ticket list (L14) Deferred | [api.md](api.md), "Widget and block wire format"; [repository.md](repository.md), "`frontend/` (built in Milestone U, except where marked)"; [modules.md](modules.md), "daily_focus (MVP, L9)" | D18, D28 |
| 9 | Controlled visual component system | Aligned; the `person` and `kanban` blocks Deferred (L14) | [api.md](api.md), "Widget and block wire format"; [repository.md](repository.md), "`schema/` (built)"; [mvp-and-future.md](mvp-and-future.md), "Explicitly excluded from the MVP" | G5 |
| 10 | Visual system requirements | Aligned; the Jira pack (L14), calendar pack (L16) and `interview_prep` (L20) Deferred | [mvp-and-future.md](mvp-and-future.md), "In the MVP" (Widgets row), "Post-MVP layers" | D18 |
| 11 | Safety and validation | Aligned | [security.md](security.md), "Trust boundaries", "Prompt and tool injection", "Tool and agent permissions" | G4, G5 |
| 12 | Human approval | Aligned; the permission allow path (L12) Deferred; sending email stays out until its own ADR | [security.md](security.md), "Approval model (D9, D23, D26, ADR-9)"; [tasks-and-workflows.md](tasks-and-workflows.md), "Approval-required tasks"; [integrations.md](integrations.md), "Email (post-MVP, L17)" | D14, D26, ADR-009 |
| 13 | Tool and integration architecture | Aligned with change: the runtime is coupled to the Claude Agent SDK and Claude Code, behind the provider-neutral `AgentRuntime` contract (ADR-025), with a local model as a second runtime in L22 (ADR-027, planned); Jira (L14), code hosts (L15), calendar (L16) and email (L17) Deferred | [integrations.md](integrations.md), "Adapter approach", "Claude and LLM providers"; [technology.md](technology.md) | D1, D12, D19, T1, ADR-001 |
| 14 | Agent delegation | Aligned | [agents.md](agents.md), "Subagent contract", "Direct versus delegate versus hand off" | none |
| 15 | Observability | Aligned | [observability.md](observability.md), "Tracing", "Metrics", "Agent execution and audit logs" | G6, D17 |
| 16 | Project location | Aligned | [repository.md](repository.md), "Top level" | D6 |
| 17 | Development workflow | Aligned; documentation edits (L13) and lifecycle automation (L19) Deferred | [integrations.md](integrations.md), "Development lifecycle", "Claude Code bridge (MVP, L10)" | D12, D13 |
| 18 | Build in layers | Aligned | [mvp-and-future.md](mvp-and-future.md), "Milestones and layers"; [implementation-checklist.md](implementation-checklist.md), "What the MVP must implement, in dependency order" | G7 |
| 19 | Suggested layers | Aligned with change: the order differs, and the layers are split and merged | [mvp-and-future.md](mvp-and-future.md), "Mapping to the goal prompt's suggested layers" | D9, D12, D28 |
| 20 | MVP | Aligned with change: larger than the smallest useful system; milestones U and A are the smallest | [mvp-and-future.md](mvp-and-future.md), "Milestones and layers", "In the MVP" | D12 to D15, D28, T2 |
| 21 | Technology evaluation | Aligned with change: only Claude was evaluated as the model provider | [technology.md](technology.md); [adr/ADR-001-runtime.md](adr/ADR-001-runtime.md) | D1, T1, ADR-001, ADR-002, ADR-003, ADR-004 |
| 22 | Architecture decision records | Aligned | [adr/README.md](adr/README.md) | ADR-001 to ADR-018 and ADR-025 to ADR-027 Accepted; ADR-019 to ADR-024 Proposed |
| 23 | Testing | Aligned | [observability.md](observability.md), "Testing levels (summary)"; [implementation-checklist.md](implementation-checklist.md), "Acceptance scenarios (S1 to S44)" | none |
| 24 | Security | Aligned | [security.md](security.md) | D8, D11, D23 |
| 25 | Future extensibility | Aligned | [modules.md](modules.md), "Manifest contract", "Enable, disable and replace"; [mvp-and-future.md](mvp-and-future.md), "Future (no layer yet)" | G3, ADR-005 |
| 26 | Expected output | Aligned: the set follows the requested sections, and this table covers the scope's own section list | [index.md](index.md), "Coverage of the requested sections", "Diagrams"; this file | none |
| 27 | Planning rules | Aligned | [implementation-checklist.md](implementation-checklist.md), "Before coding: decisions to finalise", "Assumptions to resolve (A1 to A30)" | none |
| 28 | Final goal | Aligned | [system.md](system.md), "What Friday is"; [mvp-and-future.md](mvp-and-future.md), "What the MVP proves" | T2 |

## Items the scope did not mention

Two things were added by owner decision and are not in the scope: the separation of work and personal data (D4, D11) and control of the owner's Claude Code sessions (D13). They are covered in [security.md](security.md), "Data protection and work and personal labelling (D4, D11)", and [integrations.md](integrations.md), "Claude Code bridge (MVP, L10)".
