# Data architecture

Covers request section 8. One rule shapes everything: each kind of data has one source of truth, and Friday keeps only its own operational state (principle PR4). Storage is SQLite in WAL mode via aiosqlite with numbered SQL migrations, on the `friday-data` named volume (ADR-3). Postgres, Redis and Celery are not needed for one user and one process.

## Stores

| Store | Location | Owner | Content |
|---|---|---|---|
| Friday database | `/data/db/friday.sqlite3` on the `friday-data` volume (file 0600, directory 0700) | the `friday` container | conversations, working memory, traces, proposals, runs, boards, settings, audit |
| Companion database | `host.sqlite3` in the companion's state directory (0700) | `friday-host` | its login and sessions, seen nonces, registered host-action proposals (from L6), its own append-only audit |
| Lean agent config directory | `/data/claude` on `friday-data` | the CLI in the container | the CLI's own state and transcripts, purged by class (D17, A28) |
| Voice models | `friday-models` volume at `/models` | the container | model files fetched by `friday models fetch` (L11) |
| Companion memory | process memory only | `friday-host` | pending permission request bytes, messaging tokens; never persisted |
| Sources of truth | the vault, claude-mem, git, career-roadmap repo, later Jira and Google | the owner | read live or through the reference cache |

The backend refuses to start if `/data` is not a mount point or is backed by a 9p or drvfs filesystem (checked in `/proc/self/mountinfo`). The L3 plan tightens this to an allowlist of filesystem types (`ext4`, `xfs`, `btrfs`, adjusted by the A25 spike record); adopting it is Proposed change P16.

## Source of truth per data kind

| Data | Source of truth | Friday keeps | Update rule |
|---|---|---|---|
| Code, commits | git in each repo | nothing (live `git log`) | always read live |
| Tickets | Jira (work, L14) | reference cache, TTL 2 min | writes only by approved proposal |
| Calendar, email | provider (personal only) | reference cache, TTL 5 min | same as Jira |
| Project docs, decisions, lessons, hubs, career notes | the vault | parsed INDEX, frontmatter and section offsets keyed by path plus mtime and size, with the `is-work` label | invalidate on mtime or size change; writes only via `write-note` after approval |
| Career plan | career-roadmap repo (D6) | parsed plan keyed by git HEAD | re-parse when HEAD changes |
| Past AI sessions | claude-mem | observation summaries keyed by id, with the class | treated as immutable (assumption, checked in L7) |
| Open tasks | claude-mem `work_state` | nothing | read live |
| Claude Code session state | `claude agents --json` and hook events | session rows and a hook-event log of allowlisted fields (7 days) | poll every 5 s while a tab is open or a run is active, 60 s otherwise |
| Claude Code run output | the session itself | run row with a redacted excerpt (at most 4,000 characters) and usage where available | never parse transcripts |
| Links between decisions, tasks, runs, commits, tickets | the linked notes and systems | derived link index (L13) | rebuilt from the sources |
| Conversations, summaries, task state, traces, approvals, boards, module settings, audit log | Friday SQLite | all of it | Friday is the owner |

## Core entities and relationships

```mermaid
flowchart LR
  Conv["conversation"] --> Turn["turn"]
  Conv --> Summ["summary"]
  Conv --> TS["task_state"]
  Conv --> Trace["trace"]
  Trace --> Span["span"]
  Span --> Payload["payload"]
  Trace --> Prop["proposal"]
  Prop --> Run["run"]
  Run --> Sess["session"]
  Conv --> Widget["widget on board"]
  Prop --> Audit["audit_log"]
```

- A conversation has many turns, versioned summaries, task-state rows, traces and widgets.
- A trace has a span tree; a span may point to a payload (purged by retention, metadata kept).
- A proposal belongs to the request (trace) and conversation that created it. A handoff proposal leads to at most one run; a run is linked to its proposal, conversation, request trace and `brief_sha256`, and to a Claude Code session once learned.
- Every proposal transition writes an audit row. The companion keeps its own audit of host actions.

## Persistence, caching, audit and history

| Concern | Rule |
|---|---|
| Pragmas | `journal_mode=WAL`, `busy_timeout=5000`, `foreign_keys=ON`, `synchronous=NORMAL` |
| Migrations | numbered SQL files (`0001_init.sql`, ...), applied in one transaction each, idempotent; module tables are prefixed `<module>_` with migrations under the module. Move to Alembic only if the schema passes about 20 tables or moves to Postgres. |
| Caching | the reference cache only: disposable, keyed by source version (mtime and size, git HEAD, record id, TTL), never authoritative, shown only with its source stamp, "stale, from <time>" when the source is unreachable |
| Audit | `audit_log` is append-only (SQLite triggers reject UPDATE and DELETE): login, module enable and disable, changes to the work-sources and messaging settings, and for proposals created, approved, rejected, expired, executed, verified, failed, with argument hashes. The triggers guard against mistakes, not against a same-user process. |
| Retention (D17) | payloads of work-class spans 7 days, personal 30 days; the lean CLI's transcripts by the conversation's class (7 or 30 days); metadata kept indefinitely; conversations, boards and proposals until the owner purges them; `retention_task` runs hourly (L4, extended by class in L7) |
| Purge commands | `friday traces purge --before <date>`, `friday conversations purge` (on the read-only CLI; see P17) |
| Revisit trigger | a second process writes, traces pass 1 GB, or full-text search over traces is needed (try SQLite FTS5 first) (ADR-3) |
| Backup and restore | not specified by the design; ADR-019 (Proposed) |

## Initial schema proposal

Origin column: "L3 plan" means the exact columns of the L3 plan's `0001_init.sql`; "design" means columns the design lists; "proposed" means new in this document (ADR-022, status Proposed) and open to change at the layer that builds the table. Types are SQLite types.

### Migration 0001 (L3, from the L3 plan)

| Table | Columns | Origin |
|---|---|---|
| `schema_migrations` | `version INTEGER PRIMARY KEY`, `applied_at TEXT NOT NULL` | L3 plan |
| `login_tokens` | `token_hash TEXT PRIMARY KEY`, `created_at TEXT NOT NULL`, `expires_at TEXT NOT NULL`, `used_at TEXT` | L3 plan |
| `web_sessions` | `id_hash TEXT PRIMARY KEY`, `csrf_token_hash TEXT NOT NULL`, `created_at TEXT NOT NULL`, `expires_at TEXT NOT NULL`, `last_seen_at TEXT NOT NULL` | L3 plan |
| `audit_log` | `id INTEGER PRIMARY KEY AUTOINCREMENT`, `ts TEXT NOT NULL`, `actor TEXT NOT NULL`, `action TEXT NOT NULL`, `target TEXT`, `args_sha256 TEXT`, `data_class TEXT CHECK (data_class IN ('work','personal'))`; triggers `audit_log_no_update`, `audit_log_no_delete` | L3 plan |
| `traces` | `trace_id TEXT PRIMARY KEY`, `conversation_id TEXT`, `started_at TEXT NOT NULL`, `ended_at TEXT`, `status TEXT`, `outcome TEXT`, `data_class TEXT NOT NULL`, `model TEXT`, `input_tokens INTEGER`, `output_tokens INTEGER`, `cache_read_tokens INTEGER`, `cache_write_tokens INTEGER`, `cost_usd REAL`, `ttft_ms INTEGER`, `total_ms INTEGER` | L3 plan |
| `spans` | `span_id TEXT PRIMARY KEY`, `trace_id TEXT NOT NULL REFERENCES traces`, `parent_span_id TEXT REFERENCES spans`, `name TEXT NOT NULL`, `kind TEXT NOT NULL`, `started_at TEXT NOT NULL`, `ended_at TEXT`, `status TEXT`, `attributes_json TEXT NOT NULL DEFAULT '{}'`, `payload_ref TEXT`, `data_class TEXT NOT NULL`; index `spans_by_trace` | L3 plan |
| `payloads` | `payload_ref TEXT PRIMARY KEY`, `trace_id TEXT NOT NULL REFERENCES traces`, `data_class TEXT NOT NULL`, `created_at TEXT NOT NULL`, `body TEXT` (purged by retention) | L3 plan |

Span kinds: `request`, `decision`, `model_turn`, `tool_call`, `retrieval`, `subagent`, `approval`, `external_call`, `summary`, `handoff`, `claude_run`, `hook_event`, `permission_decision`.

Meaning of `traces.model` and the figures (P27, ADR-026; no new column): `model` and the model span attributes hold the full `provider:model` value, and a value with no colon means Claude, so the migration 0001 values stay valid. `cost_usd` and the cache token columns are NULL when a provider reports no such figure, never 0. The Traces view and its mock schema accept null for them in L8.

Planned for L22 (P30): the retry stores `retry_of` on the request's record, unique among retries that have not failed. Which table holds it is settled when the L22 plan is written.

### Migration 0002 (L4, columns from the design)

| Table | Columns | Origin |
|---|---|---|
| `conversations` | `id`, `created_at`, `title`, `data_class`, `trust` | design |
| `turns` | `id`, `conversation_id`, `seq`, `role`, `text`, `data_class`, `trust`, `created_at` | design |
| `summaries` | `conversation_id`, `version`, `text`, `data_class`, `trust`, `created_at`, `trace_id` | design |
| `task_state` | `id`, `conversation_id`, `kind`, `ref`, `status` (`open`, `done`, `waiting_approval`), `updated_at` | design |

### Later tables (L6 to L18)

| Table | Columns | Layer | Origin |
|---|---|---|---|
| `proposals` | `id`, `module`, `tool`, `args_json`, `args_sha256`, `preview`, `created_at`, `expires_at` (24 h), `status` (`pending`, `rejected`, `expired`, `executing`, `executed`, `verified`, `failed`; ADR-021 proposes `unknown`); only `status` changes; proposed additions: `conversation_id`, `trace_id`, `data_class`, `host_action INTEGER` (registered with the companion), `companion_id`, `error`, `reject_note` | L6 | design; additions proposed |
| `module_settings` | proposed: `module TEXT PRIMARY KEY`, `enabled INTEGER`, `settings_json TEXT`, `updated_at TEXT` | L6 | design names the table; columns proposed |
| `outcomes` | the outcome lives in `traces.outcome`; proposed view-backing columns if a table is needed: `trace_id`, `capability`, `outcome`, `proposal_id`, `run_id`, `final_at` | L6 | design defines outcomes, not a table; proposed |
| `widgets` (no separate boards table) | proposed: `widgets(widget_id TEXT PRIMARY KEY, conversation_id, request_trace_id, type, fields_json, blocks_json, source, as_of, data_class, created_at, closed_at)`; the board is the ordered set of open widgets, capped at 12 | L8 | design says boards persist in SQLite; columns proposed |
| reference cache | proposed: `ref_cache(source TEXT, key TEXT, version TEXT, data_class TEXT, body TEXT, fetched_at TEXT, expires_at TEXT, PRIMARY KEY (source, key))` | L7 | proposed |
| `runs` | `run_id`, `repo`, `mode` (`ask`, `task`), `kind` (`sdk`, `background`), `session_id`, `parent_session_id`, `permission_mode`, `status` (`proposed`, `starting`, `working`, `waiting`, `done`, `failed`, `stopped`, `timed_out`, `cancelled`, `unlinked`; ADR-022 proposes `error`), `started`, `ended`, `usage`, `cost_usd`, `result_excerpt` (at most 4,000 characters, redacted), `data_class`, `proposal_id`, `conversation_id`, `request_trace_id`, `brief_sha256` | L10 | design |
| `claude_code_sessions` | proposed: `session_id`, `cwd`, `project`, `data_class`, `kind`, `state`, `waiting_for`, `started_at`, `last_activity_at`, `friday_started INTEGER`, `seen_at` | L10 | design names session rows; columns proposed |
| `claude_code_hook_events` | proposed: `id`, `session_id`, `event`, `ts`, `fields_json` (allowlisted fields only), `data_class`; kept 7 days | L10 | design names the log; columns proposed |
| `research_jobs` | `id`, `conversation_id`, `brief_sha256`, frozen queries, `status`, `started`, `ended`, `result_ref`, `usage`; proposed addition `data_class` (the brief passes the work-class check, but results can still carry work content) | L18 | design; `data_class` proposed |
| `links` | `from_ref`, `to_ref`, `kind`, `evidence_ref`, `seen_at`; proposed addition `data_class` (the higher class of the two ends), so retention and the class refusals can act on links | L13 | design; `data_class` proposed |
| owner preferences | no own table: proposed in ADR-020 as the `module_settings` row of the always-on `core` module (for example reduced motion, which the preview keeps only in page state today) | L8 | proposed |

Proposed (P20): `summaries` and `turns` carry `contains_run_result INTEGER` beside their trust label, set when the row includes text from a Claude Code run result; the no-handoff rule then applies to any request whose context includes a flagged row.

### Companion database

| Table | Columns | Layer | Origin |
|---|---|---|---|
| `login_tokens`, `web_sessions` | as in migration 0001 | L3 | L3 plan |
| `seen_nonces` | `nonce TEXT PRIMARY KEY`, `ts INTEGER NOT NULL` (rows older than 120 s deleted) | L3 | L3 plan |
| `audit_log` | as in migration 0001, with the same triggers | L3 | L3 plan |
| `host_proposals` | proposed: `id`, `container_proposal_id`, `op`, `args_json`, `args_sha256`, `preview`, `created_at`, `expires_at`, `status` (same transitions as `proposals`, including the proposed `unknown`), `confirmed_at`, `data_class` (copied from the container proposal at `proposal_register`); registrations rate-limited to 30 per hour; `friday-host proposals purge --class <class> --older-than <days>` deletes argument bodies past their class limit and is called by the container's retention task and purge commands over the channel | L6 | design describes the record; columns proposed |

## Data classes

Every retrieved item carries `data_class` (`work` or `personal`) (D4, D11): vault notes from `is-work` on the path; claude-mem records from `is-work` on the project path (unclassifiable counts as work); Jira always work; code hosts by the repo's `repos.toml` class. The label travels through tool results, subagent output, summaries, turns and task state. A conversation's class is the highest class it ever contained. Every table above that holds content has a `data_class` column so retention and refusals can act on it.
