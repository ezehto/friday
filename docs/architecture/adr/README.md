# Architecture decision records

One file per decision. ADR-001 to ADR-018 carry the design's ADR-1 to ADR-18 (design section 30) with the same meaning; their status is Accepted. ADR-019 to ADR-024 are new and Proposed: they fill gaps the design leaves open and are not decided until the owner accepts them (see Proposed changes in [../index.md](../index.md)). ADR-025 and ADR-026 are new and Accepted by the owner on 2026-12-15, and ADR-027 on 2026-12-16.

Each file has: Status, Origin, Decision, Context, Options, Recommended approach, Reasoning, Trade-offs, When to revisit, and a Note where a contradiction or a later owner answer is flagged. A later decision that changes an Accepted ADR's wording is a dated `## Amendment` section at the end; the original text stays as it was.

| ADR | Title | Status | Decisions | Note |
|---|---|---|---|---|
| [ADR-001](ADR-001-runtime.md) | Runtime | Accepted | D1 | lean agent only since D12; amended 2026-12-15 (ADR-025) and 2026-12-16 (ADR-027, D1) |
| [ADR-002](ADR-002-backend-framework.md) | Backend framework | Accepted | | |
| [ADR-003](ADR-003-storage.md) | Storage | Accepted | | flagged reason contradiction (P6) |
| [ADR-004](ADR-004-frontend.md) | Frontend | Accepted | D28 | built in Milestone U |
| [ADR-005](ADR-005-module-mechanism.md) | Module mechanism | Accepted | | |
| [ADR-006](ADR-006-vault-access-path.md) | Vault access path | Accepted | D7, D16 | D7 wording flagged (P14) |
| [ADR-007](ADR-007-claude-mem-access-path.md) | claude-mem access path | Accepted | D9 | |
| [ADR-008](ADR-008-voice-stack.md) | Voice stack | Accepted | D5, D10 | |
| [ADR-009](ADR-009-approval-mechanism.md) | Approval mechanism | Accepted | D9, D23 | amended 2026-12-15 (ADR-025) and 2026-12-16 (P30) |
| [ADR-010](ADR-010-model-routing.md) | Model routing | Accepted | | amended 2026-12-15 (ADR-026) |
| [ADR-011](ADR-011-conversation-context-ownership.md) | Conversation context ownership | Accepted | | decided finally by A6 in L4; amended 2026-12-15 (P25) |
| [ADR-012](ADR-012-tool-exposure.md) | Tool exposure | Accepted | D9 | |
| [ADR-013](ADR-013-hybrid-runtime.md) | Hybrid runtime | Accepted | D12, D23 | |
| [ADR-014](ADR-014-session-interaction-mechanism.md) | Session interaction mechanism | Accepted | D13, D15 | |
| [ADR-015](ADR-015-permission-view.md) | Permission view | Accepted | D14, D20, D22 | |
| [ADR-016](ADR-016-event-bus.md) | Event bus | Accepted | | |
| [ADR-017](ADR-017-workflow-engine.md) | Workflow engine | Accepted | D9 | |
| [ADR-018](ADR-018-containerization-and-host-companion.md) | Containerization and the host companion | Accepted | D19, D25, D26, D27 | amended 2026-12-16 (P29); L3 owner answers (P3, P4, P5), owner-answered 2026-11-20, to be ratified |
| [ADR-019](ADR-019-backup-and-recovery.md) | Backup and recovery of local state | Proposed | D17 | P8 |
| [ADR-020](ADR-020-owner-preferences.md) | Owner preferences storage | Proposed | D9 | P9; can be deferred to L8; the L22 role picker (P30) needs it |
| [ADR-021](ADR-021-startup-recovery.md) | Startup recovery of interrupted work | Proposed | D26 | P10; adds status `unknown` |
| [ADR-022](ADR-022-operational-schema.md) | Operational schema for tables named without columns | Proposed | D11, D17 | P11; could be a reference schema in data.md instead |
| [ADR-023](ADR-023-release-versioning-and-rollback.md) | Release versioning and rollback | Proposed | D19 | P12 |
| [ADR-024](ADR-024-container-log-rotation.md) | Container log rotation | Proposed | | P15 |
| [ADR-025](ADR-025-provider-neutral-runtime-contract.md) | Provider-neutral AgentRuntime contract and the execution wrapper as tool gate | Accepted | D1, D27 | P24; accepted 2026-12-15 |
| [ADR-026](ADR-026-role-to-model-resolver.md) | Role-to-model resolver | Accepted | | P26; accepted 2026-12-15 |
| [ADR-027](ADR-027-native-ollama-runtime.md) | Native Ollama runtime with a Friday-owned loop | Accepted | D1 (amended), D19 | P28; accepted 2026-12-16 after spike A30 |

Adding an ADR: copy the section headings of an existing file, take the next number, set Status to Proposed, and add a row here and a Proposed change in the index. An ADR becomes Accepted only by the owner's decision, recorded with its date.
