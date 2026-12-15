# External integrations

Covers request section 7. Core code depends on small protocols; modules bring implementations (adapters). Every adapter that must touch the host goes through a typed companion operation (D19, ADR-18). Integrations are siblings under Friday, not layers of a stack (D2).

## Adapter approach

| Protocol | MVP implementation | Later |
|---|---|---|
| `VaultReader` | `vault_fs` (read-only files on the `/vault` mount) | none planned |
| `VaultWriter` | companion `vault_scan`, `vault_write` (`vault_git.py` on the host) | none planned |
| `MemorySource` | companion `mem_*` proxy over fixed claude-mem routes | a claude-mem MCP client if the HTTP routes change |
| `RepoHistory` | companion `git_*` with hardened git, repos from `repos.toml` only | none planned |
| `TaskTracker` | none | `atlassian_mcp` (L14) |
| `CalendarSource`, `MailSource` | none | `google_calendar` (L16), `gmail` (L17), personal accounts only |
| `CodeHost` | none | `github` (`gh` CLI) and `gitlab` (`glab` CLI or REST), through the companion (L15) |
| `ClaudeCodeRunner` | companion `run_start`, `run_continue`, `run_cancel` (`ask` via the SDK, `task` via `claude --bg`) | none planned |
| `SessionSource` | companion `agents_list`, `events_subscribe`, plus its hook-event log | none planned |
| `SessionMessenger` | companion `session_send` (opt-in per session, behind its gate) | none planned |
| `SttProvider`, `TtsProvider` | `moonshine`, `kokoro` (`piper` optional) | Pipecat pipeline (L21); paid vendors only on ADR-8's trigger |
| `WebSource` | none | research module (L18); search provider chosen when the layer starts |
| `AgentRuntime` | `ClaudeSdkRuntime`, `ScriptedRuntime` for tests; `OllamaRuntime` from L22 (planned, ADR-027) | another model provider would be a new runtime behind the provider-neutral contract of ADR-025 (tension T1 below) |

Common rules:

- Adapters raise `AdapterError(kind)` with `kind` in `unavailable`, `auth`, `rate_limited`, `invalid`, `not_found`.
- After 3 consecutive `unavailable` errors an adapter is marked degraded for 60 s and answers immediately with that error (about 20 lines in core, no library). `adapter.degraded` is published.
- Each adapter has a `health()` check shown on the Modules view.
- Subprocess adapters use argument lists, never a shell, and only allowlisted verbs.
- Every result is labelled with a data class and wrapped in the untrusted envelope by the execution wrapper.
- Each adapter declares four retrieval levels (metadata, summary, relevant sections, full item); its tools default to metadata.
- Each adapter has a contract check: synthetic fixtures in CI, live in `make contract` (local only, D8).

## Diagram: external integrations

```mermaid
flowchart LR
  Mods["Modules"] --> Proto["Adapter protocols"]
  Proto --> VaultFS["vault_fs: read-only mount"]
  Proto --> HostC["host_client"]
  Proto --> Voice["Local STT and TTS"]
  Proto --> SDK["Agent SDK runtime"]
  SDK --> Provider["Model provider"]
  HostC --> Comp["friday-host companion"]
  Comp --> VaultScript["vault_git.py verbs"]
  Comp --> Mem["claude-mem worker"]
  Comp --> Git["Hardened git"]
  Comp --> CC["Claude Code CLI and sessions"]
  Comp -.->|"post-MVP"| Later["Jira, code hosts, Google"]
```

## Integration cards

### Obsidian vault (MVP, L7)

- Role: the owner's notes, decisions, lessons, project hubs and career notes (Personal and Work); source of truth for knowledge.
- Read: `VaultReader` over the read-only `/vault` mount, four layers ([memory-and-context.md](memory-and-context.md)), ADR-6.
- Write: new notes only, through `vault_git.py write-note --new` after the owner's confirm, executed by the companion (D7), followed by `vault_git.py index` (D16). No commits; the owner's end-of-day command commits. Missing script features (for example a template-render verb, A9) are added in the vault tooling's own repository, not in Friday (D7).
- Labels: `is-work` per path, cached. The work-sources setting excludes Work paths (D4).
- Verbs allowlisted in the companion: `scan-text`, `write-note --new`, `index`, `hub-for`, `is-work`.

### claude-mem (MVP, L7)

- Role: memory of past AI sessions and the `work_state` task lists.
- Access: companion read proxy over fixed routes of the local worker on `127.0.0.1:37700`; `work_state_read` through the worker's MCP endpoint (ADR-7). The container cannot reach host loopback under Docker Desktop's default networking (A25, unverified).
- Writes: none in the MVP (D9). From L13, `mem_save` as a confirmed companion operation, built from server templates and redacted first.
- Labels: `is-work` on each record's project path; unclassifiable records are work (A4).

### git (MVP, L9)

- Role: code and commit history, project activity.
- Access: companion only, repos in `repos.toml` only, as `git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -c core.pager=cat -C <realpath> <verb>` with `GIT_CONFIG_NOSYSTEM=1` and `GIT_TERMINAL_PROMPT=0`. Verbs: `log` (with `--no-ext-diff --no-textconv`, never `-p`), `rev-parse`, `status --porcelain` (S-N1).
- Writes: never. Commits happen only inside Claude Code runs under the owner's rules.

### Claude and LLM providers

- Lean agent: Claude Agent SDK for Python with the subscription login (D1, ADR-1), through the owner's credentials file mounted read-only (D25). Exit path: setting `ANTHROPIC_API_KEY` switches the same code to pay-per-token billing, nothing else changes (verified 2026-11-20 from SDK docs). If A29 shows refresh needs write access, the lean agent runs through the companion with the host login (D27).
- Models: `sonnet` main loop and subagents, `haiku` summary call only (ADR-10). Local models (L22) serve only Friday's own agents, and no default changes without the eval (ADR-026).
- Provider coupling (tension T1 with the owner's original scope): the lean loop sits behind `AgentRuntime` in `core/runtime/`; tools, approvals, widgets, memory, tracing and modules never import the SDK. The contract is provider-neutral (ADR-025): a runtime takes one assembled prompt and the execution wrapper, which is also the authoritative tool gate. A second provider costs a new `AgentRuntime` that maps tool calls, streaming, usage and isolation, retuned prompts and an eval rerun. The one decided is `OllamaRuntime` (ADR-027, L22, planned): Ollama's native `/api/chat` over `httpx`, with Friday's own tool loop. Claude Code handoffs always stay on Claude. The bridge has no provider-neutral form, because its purpose is the owner's Claude Code setup.
- Rejected: a thin shell around full Claude Code for every request, a raw Messages API loop (needs API billing), LangGraph or another agent framework (DECIDED, ADR-1).

### Claude Code bridge (MVP, L10)

Covers D13: (a) see sessions, (b) start or continue a run and report the result, (c) message a live session, (d) show a permission request and deny it (D14). Every host-touching operation runs in the companion. Facts below were verified 2026-11-20 against Claude Code 2.1.329 docs unless marked; unverified items have assumption ids and L5 spikes.

Repos, one registry (S-N1): `repos.toml` in the companion's config directory is the only list of repos Friday acts on or reads with git. Each entry: name, canonical realpath, class (`personal` or `work`), `public` flag. Only the owner edits it (by hand or `friday-host repos add <path>`, which canonicalizes and refuses symlinks). Vault hub `repos:` fields are never used to choose a repo. The companion resolves the realpath, runs `hub-for` and `is-work`, refuses a class mismatch with `repos.toml`, and checks the realpath again at execute time.

Trust-file check (S-F2): headless full-setup runs skip the workspace trust dialog, so project hooks and `.mcp.json` run unprompted (verified). Each `task` proposal shows whether HEAD or the working tree changed since the last approved run and lists any change under `.claude/**`, `.mcp.json` and `.git/config`, compared by git hash.

Run modes (ADR-14):

| Mode | Mechanism (in the companion) | Why |
|---|---|---|
| `ask`: questions and reviews that only read | SDK `query()` with `setting_sources=["user"]` and a strict empty MCP configuration (A27); preset Claude Code system prompt; `cwd=<repo>`; `permission_mode="plan"`; explicit tools Read, Glob, Grep (Skill only if the spike shows skill shell commands stay blocked); `can_use_tool` refuses paths outside the repo realpath; the same deny list in `disallowed_tools` (A19); 600 s limit | structured result with session id, usage and cost; no project code runs at start |
| `task`: anything that can write | `claude --bg --permission-mode <mode>` from the repo cwd with the full setup, prompt on stdin or after `--` (A17); mode `default` or `acceptEdits`, never `bypassPermissions`; `acceptEdits` denies writes to `.claude/settings*.json`, `.claude/hooks/`, `.claude/agents/`, `.claude/commands/`, `.claude/skills/`, `.mcp.json`, `.git/config`, `.git/hooks/` (A22), and the companion re-hashes those paths after the run | the session outlives Friday, can be attached with `claude attach <id>`, appears in `claude agents --json`, and its permission prompts reach the terminal and the Permissions view |

Why `ask` and `task` differ (S-F2): an `ask` run drops project settings entirely rather than vetting every file a project hook or MCP command might reference, because the project is the untrusted side and a read-only question gains nothing from project hooks. The brief tells the run to read the project's instruction file as a data file, so the project's conventions still inform the answer. Permission requests from Friday-started `ask` runs never reach the Permissions view, because `can_use_tool` denies them in process. `task` runs need the full setup by D12, so for them the protection is the trust-file check and the owner's click.

Rejected for `task`: `claude -p` (no attach) and the SDK (the run dies with its process). Inputs are validated before any command is built: a repo must be a `repos.toml` key, every session or run id a UUID present in `claude agents --json` or the run table; arguments are a list, never a shell; the prompt is never a bare argument.

Session id of a background run (A20): taken from what `claude --bg` prints; fallback the single new `claude agents --json` entry with the run's cwd and `startedAt` within 10 s; two candidates mark the run `unlinked` for the owner to pick.

Continuing a session: if it is active or its state is unknown, the companion forks it (`--fork-session`), because two processes resuming one session can lose messages; it resumes in place only when not listed as active. The companion passes its own flags again, since resume does not restore them. `ask` continues use SDK resume with fork; `task` continues use `claude --bg --resume <id> --fork-session` (unverified, A17).

Sessions view (a): `claude agents --json --all`, polled by the companion every 5 s while a dashboard tab is open or a run is active and every 60 s otherwise, plus hook events. Shown per session: project (via `hub-for`), class (via `is-work`, work when undecidable), name, kind, state, status, `waitingFor`, `startedAt`, last activity, whether Friday started it, an attach hint. SDK `list_sessions()` may fill a "recent" list (A15). Transcripts are never parsed (principle PR9).

Messaging (c, D15, D24): built in the MVP behind a module setting that is off by default and stays off until a security review of the built code passes.

- Mechanism: each session has an inbox Unix socket, and Claude Code exports `CLAUDE_CODE_MESSAGING_SOCKET` and `CLAUDE_CODE_MESSAGING_TOKEN` to hooks and Bash. The first line sent is `{"type":"auth","token":"<token>"}`, then the message (the format after the auth line is unverified, A12).
- Tokens are collected per session, never for all sessions, and held only in companion memory, never in the container. For a Friday-started session the SessionStart hook passes them only with a valid `FRIDAY_RUN_ID`: a random 128-bit, single-use value the companion set at launch and bound to the run's cwd, launch time and learned session id (S-N4, A21). For any other session the owner runs `! friday-hook share-inbox` inside it; the helper prints a short code in that terminal, and the request stays pending until the owner enters the same code in the dashboard. Tokens are dropped on SessionEnd.
- Before connecting, the companion checks the socket path (inside the runtime directory the spike records, owned by the owner's uid, a socket, not a symlink) and the peer process (its credentials match the pid `claude agents --json` lists for that session) (A12).
- On the receiving side the message arrives as plain text; it cannot approve anything or change config; it passes the receiver's `crossSessionInbound` setting (accept, hold or refuse); receivers in bypass mode hold it for approval.
- Receiver-side safety (S-N3): an agent draft whose text starts with `/`, `!`, `#` or `@` is refused; an owner-typed message with such a start is shown escaped and needs an extra confirm; every send confirmation shows the receiver's permission mode; agent drafts go only to sessions in `default` mode.
- Drafts and sends: nothing is sent automatically. Owner-typed text and agent drafts (`session_message_draft`, always a proposal) are confirmed on the companion page under the rendering rules in [security.md](security.md). Agent drafts are capped at 2,000 characters, expire after 10 minutes and are bound to the session id and its last-activity stamp (newer activity invalidates the draft); sends are limited to 6 per session per hour. Audit rows carry hashes only.
- Reading the reply from outside is not documented: the panel follows status in `claude agents --json` and the session's next Stop and Notification events (A14) and points to the terminal for the full reply.
- Conditions for switching the setting on (the D24 gate): the messaging spike shows that a wrong or missing token is refused, that the socket is owned by the user with tight modes, that peer credentials work, how the receiver presents an inbound message, whether a leading `/` or `!` is executed by the receiver, and that the receiver's inbound hold setting works; S-N3 and S-N4 are implemented; the limits above hold; the security review of the built code passes.
- Fallback if A12 fails: no live messaging; continue by fork covers the need (D15).

Permission view (d, D14, ADR-15): PermissionRequest is a `command` hook running `friday-hook permission`. The helper checks the socket directory (owned by the user, 0700, not a symlink, S-F1), connects to the companion's hook socket, sends a fresh nonce, the raw request bytes and `HMAC-SHA256(secret, "hello" || nonce)`. The companion forwards a pending item to the Permissions view. On the owner's deny, typed by him and confirmed on the companion page, the companion replies with `HMAC-SHA256(secret, nonce || request_sha256 || decision || message)`; the helper prints a `deny` decision only when the HMAC is valid. Any other reply, an `allow`, a bad HMAC, a timeout or any error prints nothing and exits 0, so the prompt stays in the terminal. Hold time 20 s with a 25 s hook timeout (D22). The allow path is L12.

Hook installation (D20): hook entries go in the owner's global Claude Code settings file, beside his existing hooks. Friday never writes that file. `friday-host hooks install-helper` copies `friday-hook` to a fixed path; `friday-host hooks print --set sessions|permissions|messaging` prints a JSON merge block; the owner makes a dated backup and applies it himself. All hooks are `command` hooks to a Unix socket; none uses HTTP. The hook secret is its own 0600 file.

| Hook set | Event | Timeout | Fields kept | Used for |
|---|---|---|---|---|
| sessions | Stop | 3 s | session_id, cwd, hook_event_name, permission_mode, time; any reply field A14 finds, capped at 400 characters and redacted | turn finished, run result fetch, last activity |
| sessions | Notification | 3 s | common fields, notification type, message capped at 200 characters | waiting, `permission_prompt` |
| sessions | SessionEnd | 3 s | common fields | session gone, token dropped |
| permissions | PermissionRequest | 25 s | raw request bytes in companion memory only; shown: tool_name and every field of tool_input | Permissions view (deny) |
| messaging | SessionStart | 3 s | session_id, socket path and token, only with a valid `FRIDAY_RUN_ID` | messaging for Friday-started sessions |

UserPromptSubmit and PostToolUse are not installed. Socket messages are rate-limited (50 per second per session, at most 20 pending permission items) and dropped when their session id is not listed by `claude agents --json` after one re-poll. Hook bodies are never logged or traced. Events from lean runs are dropped.

No sandbox read-deny (D21): any of the owner's sessions can read the hook secret and forge hook messages; the impact is limited to false or hidden entries in the Sessions and Permissions views. No control assumes such a rule.

### Email (post-MVP, L17)

Personal Gmail behind `MailSource`, read-only first; OAuth with scopes requested incrementally (exact scope names unverified, checked when the layer starts); read-scoped token as a compose secret for the container, write-scoped token only in the companion (S-N7). Sending stays out until a separate ADR. Proposals made with email in context carry a provenance banner. Work email never (D4).

### Calendar (post-MVP, L16)

Personal Google Calendar behind `CalendarSource`; event changes only as proposals executed by the companion; same OAuth and token rules as email. Work calendar never (D4).

### Jira (post-MVP, L14)

Work Jira through the Atlassian connector the owner already uses. Default (A10, the owner may correct): the `atlassian_mcp` adapter connects to the Atlassian v2 MCP endpoint directly as an MCP client from inside Friday, exposes 4 wrapped tools (search, get, comment-draft, transition-draft), and labels every result `work`. The claude.ai connector is not used, because enabling it loads every claude.ai connector and its full tool list, and the v1 endpoint is deprecated. Comment and transition only as proposals executed by the companion. Jira tools disappear when work sources are off.

### Code hosts (post-MVP, L15)

GitHub and GitLab behind one `CodeHost` protocol (pull requests, CI status, review requests) through the `gh` and `glab` CLIs with fixed verbs, via the companion; read-only first; data class from the repo's `repos.toml` class. `gh` was missing on the host when the design was written (verified 2026-11-20); `glab` presence is unverified.

### Research and other future APIs

Research (L18): `web_search` and `web_fetch` behind `WebSource`, held only by the `researcher` agent; queries frozen at approval; URL safety (http and https only, every hostname resolved and refused if loopback, private or link-local, re-checked on each redirect, S-N8); size caps; no downloads, forms or logins.

Future integrations follow the same pattern: a protocol for the capability, an adapter per product, a module manifest that exposes read tools and declares any write as approval-required. Mapped ideas, each starting read-only: finance (`FinanceSource`), health (`HealthSource`), home automation (`HomeControl`, every command `destructive`), news (research plus automation), document analysis (`DocumentSource`), more communication platforms (`MailSource` or `ChatSource`), more project-management systems (`TaskTracker`), more development tools (`CodeHost` or a new protocol).

## Development lifecycle

| Stage | What Friday does | Mechanism | From |
|---|---|---|---|
| Idea | captures it | vault capture proposal into the inbox | L7 |
| Requirement | hands the idea to a session that writes the requirement with the owner's workflow | `task` handoff naming the owner's engineering workflow in the brief | L10 |
| Clarification | shows that the session waits on a question | Sessions view, messaging | L10 |
| Architecture | asks for a design or design review, then records the decision | `ask` or `task` handoff; vault decision proposal | L10, L7 |
| Plan | the run writes the plan into the repo | `task` handoff | L10 |
| Task breakdown | shows open tasks; the session that made the plan owns them | claude-mem `work_state`, read only | L9 |
| Implementation | starts and follows the run | `task` handoff, `claude_run` widget | L10 |
| Testing | shows the run's own test results | run excerpt | L10 |
| Review | asks for a review with the owner's review skill | `ask` handoff | L10 |
| Documentation | repo docs through runs; vault notes through proposals; edits later | `task` handoff, vault proposals | L10, L7, L13 |
| Knowledge capture | decisions and lessons as vault proposals; runs record into claude-mem themselves | vault proposals, A16 | L7, L10 |
| Improvement | cost, outcomes and failures; weekly reviews later | traces, reports, eval set; automation | L4, L9, L19 |

Never bypassed: Friday makes no commits, pushes or branch changes of its own; never writes `work_state`; never writes repo or vault files directly; never runs vault commands or commits the vault; never writes claude-mem's database directly.
