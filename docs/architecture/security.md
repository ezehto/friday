# Security and the approval model

Covers request section 10. Security is built in from L3. The one rule above all others:

> **Only the owner approves.** No agent, subagent, tool, voice command, widget, tap-to-ask, keyboard shortcut, CLI credential, event subscriber or hook can approve, reject, deny, send, cancel or start a sensitive action. Approve and reject exist only as browser actions with the session cookie and CSRF token of the page that executes them, and every host action is confirmed on the companion's own page (D26). There is no automatic approval of any kind, and settings never loosen approval (D9).

## Trust boundaries

(1) browser to container, (2) container to the model, (3) container and companion to each source, (4) model output to the page, (5) model tool calls to side effects, (6) container to companion. Inbound content crossing 3 is untrusted data, and so is working memory built from it. Model output crossing 4 and 5 is untrusted input to the validators and the approval gate.

## The container and companion split (D19, ADR-18)

The `friday` container is the part exposed to the browser and to untrusted content; `friday-host` is the privileged part that touches the host. Invariant: a compromised container cannot cause a host action the owner did not approve. It is enforced on the host:

- The container cannot execute a host action. It can only register one with `proposal_register`; the companion stores the arguments, computes their hash and renders its own preview from them.
- The owner confirms on the companion's page (`127.0.0.1:8741`), opened from the dashboard. It has its own login (a one-time token printed by `friday-host login-url`), its own `HttpOnly`, `SameSite=Strict` cookie under a different name, its own synchronizer CSRF token, an Origin check that accepts only `http://127.0.0.1:8741`, `Sec-Fetch-Site: same-origin`, CSP `frame-ancestors 'none'` and a confirm button armed after one second. A script in the dashboard origin cannot read, frame or post to it (D26).
- The companion executes only the arguments whose hash it showed, once (compare-and-set in its own SQLite), and writes its own audit row. It rate-limits registrations to 30 per hour.
- Residual risk: a compromised container can read everything it has (the vault mount including Work notes, claude-mem results, traces, the mounted subscription credential) and send it to the model provider through the lean agent; it can create misleading proposals (their preview is still rendered by the companion from the real arguments); it can deny service. It cannot start a run, write the vault, send a message, cancel a run or answer a permission request without the owner's confirm.

## Authentication

Localhost is not a security boundary against other local processes or a malicious web page.

- No login token printed at start. `docker compose exec friday friday login-url` (or `make login`, a target from the L3 plan) prints a one-time URL with a random 32-byte token in the fragment, to that terminal only, never into logs. Each call invalidates earlier unused tokens; tokens expire after 10 minutes and are stored as SHA-256 only (SHA-256 storage from the L3 plan). The static `/login` page reads the fragment, removes it from history and posts the token to `/api/login`; the server invalidates it on first use, sets `friday_session` (`HttpOnly`, `SameSite=Strict`, 12 hours; `Path=/` from the L3 plan) and returns the CSRF token in the body. Login state survives a backend restart (hash in SQLite).
- Cookies are not isolated by port, so every state-changing request carries the synchronizer CSRF token bound to the session, and every state-changing request and WebSocket upgrade checks `Origin` (`http://127.0.0.1:8740`, plus `http://127.0.0.1:5740` only in dev mode) and refuses any `Sec-Fetch-Site` other than `same-origin`. Every request checks `Host` (DNS rebinding). No CORS headers. Every page is served with CSP `frame-ancestors 'none'`.
- The companion page has the same flow with `friday-host login-url` and its own cookie. Its server checks `Host` against `127.0.0.1:8741` only (DNS rebinding) and accepts only the Origin `http://127.0.0.1:8741` (from the L3 plan's companion policy).
- CLI and other non-browser clients (S-N2): no approve-capable credential is ever written to disk. The CLI is read-only over a container-local socket. It also has the `traces purge` and `conversations purge` commands; how that fits "read-only" is Proposed change P17.
- WSL2: with localhost forwarding every Windows process is a local process for ports 8740 and 8741, and Windows can read the WSL home, so file modes do not protect against code running on the Windows side.

## Authorization

Single user (D3): there is one human principal, the owner. Authorization therefore covers what software may do on his behalf. Multi-user authentication and roles are a non-goal (single user on localhost, D3); no change is proposed.

| Actor | May | May not |
|---|---|---|
| Owner (browser session) | everything the views offer; approve and reject container-only proposals | answer host actions outside the companion page |
| Owner (companion page session) | confirm host actions, deny permission requests (allow from L12) | |
| Lean agent | call tools of enabled modules; create proposals | approve anything; use built-in tools; fetch URLs; send anything out (no outbound tool in the MVP) |
| Subagent | read and draft tools of its module | write or destructive tools (refused at registration); delegate |
| Full-setup run | what the owner's own Claude Code settings and permission rules allow, in a `repos.toml` repo | `bypassPermissions`; for `ask`, any tool beyond Read, Glob, Grep; for `acceptEdits`, writes to trust paths |
| CLI | reads, chat requests, login URL | any state change other than chat |
| Hooks | report allowlisted fields | approve; anything when unauthenticated |
| Event subscribers | update views and rows | start a model request, execution, handoff or send (S-N9) |

## Least privilege

- Container: non-root (the owner's uid and gid), read-only root filesystem with tmpfs `/tmp`, no Docker socket, no host network, only the listed mounts. From the L3 plan, stricter than the design: tmpfs `/run/friday`, `cap_drop: [ALL]`, `no-new-privileges`.
- Per lean request: only tools of enabled modules, a deny-by-default allowlist check in the execution wrapper (ADR-025), no built-in tools (principle PR2).
- Per handoff: `repos.toml` only, a confirmed proposal for every handoff (D23), the read-only tool list and user-only settings for `ask`, path denies for `acceptEdits`, never `bypassPermissions`, at most 2 concurrent runs.
- Per tool: risk level, approval, data class, timeout, result cap.
- Per agent: read and draft tools only.
- Per companion operation: the typed set in [api.md](api.md), nothing generic. Git with hardened verbs. The vault script with allowlisted verbs (`scan-text`, `write-note --new`, `index`, `hub-for`, `is-work`). The `claude` CLI with allowlisted verbs: `agents --json`, `--bg` (with `--permission-mode`, `--resume`, `--fork-session`), `logs`, `stop`, `auth status`.

## Secrets and API credentials

| Secret | Where | Notes |
|---|---|---|
| `host_key` (companion channel) | compose secret in the container (`/run/secrets/host_key`); `host.secret` (0600) on the host | the two copies must match |
| Hook secret | its own 0600 file in the companion's config directory, never an environment variable | any of the owner's sessions can read it (D21) |
| Lean agent's subscription credential | the owner's Claude Code credentials file, mounted read-only into the container's config directory; nothing else from the owner's Claude Code directory is mounted (D25) | accepted owner risk: the container can read it. Never mounted read-write (D27) |
| Provider read tokens (L16, L17) | compose secrets, one 0600 file per provider | scopes requested incrementally, read-only first (S-N7) |
| Provider write tokens (L16, L17) | companion only | never enter the container |

No secret is baked into an image; `make check` scans the built image's history. The repo has a pre-commit and CI secret scan (gitleaks) that also covers fixtures and docs. `.gitignore` covers `*.env`, `secrets/`, data directories and `docs/design-references/`. Secrets never enter prompts, traces or tool results. The redactor runs on every outbound write and every trace payload.

## Tool and agent permissions

The lean agent's authoritative gate is the execution wrapper (ADR-025): the orchestrator fixes the request's allowlist before the model runs, and the wrapper refuses any tool name outside it, whichever runtime called, and records the refusal in the trace. It arrives in L6; L4 exposes no tools. The Claude runtime adds three extra layers: only Friday tools exist (`tools=[]`, one `friday` MCP server), `allowed_tools` is the exact list, and `can_use_tool` denies anything outside the allowlist. The SDK does not call `can_use_tool` for tools already in `allowed_tools`, so it never sees an exposed tool and is not relied on as the gate. Tool risk levels decide approval: `write` and `destructive` always require approval; `draft` touches only Friday's tables. Production actions (deploys, migrations, infrastructure) have no Friday tool; they happen only inside a `task` run under the owner's own permission rules, and a module that adds one must declare it `destructive`.

Sensitive by default: sending, deleting, updating tickets, changing calendars, production actions, modifying repositories, creating or deleting resources, writing to the vault, saving to claude-mem (from L13), starting any Claude Code run, sending a message into a live session. Denying a permission request is human-only and lives in the Permissions view.

## Approval model (D9, D23, D26, ADR-9)

| Rule | Detail |
|---|---|
| Out-of-loop execution | approval-required tools create immutable proposals; the backend or companion executes approved proposals outside the agent loop |
| Exact arguments | the approve action carries the `args_sha256` shown in the preview; a mismatch is refused |
| At most once | one compare-and-set SQL statement starts execution; a double click or replay executes nothing more |
| No retries | write tools never retry automatically; expired and rejected proposals are never retried |
| No approve-and-edit | reject with a note; the note returns to the conversation |
| Minimums | each module declares a minimum approval per tool; settings may add approval, never remove it |
| Handoffs | every handoff, including `ask`, is a proposal confirmed on the companion page; `task` adds the permission mode and the trust-file check (D23) |
| Where | container-only proposals in the Approvals view; host actions on the companion page |
| Voice | a transcript can never approve (D5) |

Permission requests (D14, ADR-15): in the MVP the dashboard shows and denies only; allowing stays in the terminal. The allow path (L12) is switched on behind a setting only after its spike and a security review of the built code. Friday sends only `behavior` and `message`, never `updatedInput` or `updatedPermissions`, so it creates no standing grants. The owner's own deny rules still win. Each decision is bound to one request by a random 128-bit `request_id` and the `request_sha256`; a mismatch, a second answer or an expired request is refused. Silence means no answer, and the prompt stays in the terminal.

## Data protection and work and personal labelling (D4, D11)

- Every retrieved item carries `data_class`; the label travels through tool results, subagent output, the summary, recent turns and task state. A conversation's class is the highest it ever contained.
- Write refusal: a note proposed from a work-class conversation must target a Work folder (checked with `is-work` on the target against the whole conversation's class).
- Handoff refusal: a work-class conversation cannot brief a run in a repo `repos.toml` marks personal or public.
- Work sources: one module setting turns them off (default on).
- Storage: work note content goes only to the model request and to Friday's SQLite and the lean CLI's transcripts on the `friday-data` volume.
- Retention (D17): work-class payloads 7 days, personal 30 days; metadata kept.
- Work client material passes to the model provider under the owner's personal subscription: an accepted owner risk (D4, D23).
- The SQLite file is 0600 in a 0700 directory. Traces can be purged.
- Public repository (D8): fixtures, logs, screenshots, style guide samples and eval prompts are synthetic; reference images stay git-ignored; no third-party logo, wordmark, emblem or franchise text (D18).

## Prompt and tool injection

The envelope and the system prompt lower the odds that injected text is followed but cannot stop it. What stops it is structural:

- Tools are fixed before the model reads content.
- The lean agent has no outbound-communication or URL-fetch tool in the MVP.
- Every side effect needs approval of the exact arguments.
- The page renders only validated text blocks; links always show their full domain and provenance.
- `board_remove` cannot touch widgets from earlier requests.
- Subagent results and working memory are untrusted too.
- Every tool result reaches the model as `<data source="..." ref="..." class="..." trust="untrusted">...</data>`, with angle brackets in the content escaped.
- At most one handoff per request and none once a run result is in context (S23, S24).
- Approved messages and `task` runs reach sessions that do have web tools, which is why both are confirmed on the companion page with the full text shown. A proposal made while email, web or other external content is in the conversation carries a provenance banner (S-N7).
- The model never writes HTML, CSS or JavaScript (principle PR6).
- A local model (L22, ADR-027) is a new network peer and may follow injected text more often (assumption, no measurement). `OllamaRuntime` neutralises chat-template markers in every input that is not the system prompt, sends no credential (a test asserts no `Authorization` header), and the service has no internet route while serving. S6 must pass 5 of 5 on the local model before the role picker and the retry button ship.

Rendering next to any approve, deny or send control: every field in full, never truncated, monospace, with line and byte counts; CR, tabs, ANSI escapes, control characters, bidi overrides and zero-width characters shown as visible markers; non-ASCII flagged with a homoglyph warning; plus cwd, project, data class, permission mode and whether Friday started the session. The companion hashes the raw received bytes, never the rendering. One modal at a time, nothing reorders under the cursor, the confirm button sits away from the first button and arms after about one second.

## Claude Code bridge controls

The highest-risk surface: the Permissions view sits next to sessions that can run Bash, and messages go into Bash-capable agents.

- Transport: `command` hooks over a Unix socket in a 0700 directory, owner, mode and symlink checked on both sides; HMAC proof; nonce and HMAC bind each reply (S-F1). The MVP helper prints only a valid `deny`.
- The lean agent never sees request content: `sessions_list` reports only "waiting for permission", and permission events never enter conversation memory.
- Hook data privacy: only five events installed, explicit field allowlists, bodies never logged or traced, pending permission inputs in companion memory only with their hash in the audit row, unknown class treated as work.
- Handoffs: `repos.toml` with realpath checks, the trust-file check, a confirmed proposal for every handoff, `ask` confinement, `acceptEdits` path denies, ids validated as listed UUIDs, prompts never bare arguments.
- Messaging: off until its gate opens (D24); tokens per session in companion memory only; socket and peer checks; receiver-side checks and limits (S-N3, S-N4); nothing sent automatically.
- No sandbox read-deny (D21): forged hook messages can only create false or hidden view entries.

## Audit logging

`audit_log` in the container is append-only (triggers reject UPDATE and DELETE): login, module enable and disable, changes to the work-sources and messaging settings, and every proposal transition with argument hashes. The companion keeps its own append-only audit of every host action it executed (handoff starts, cancels, vault writes, messages sent, permission denies), with hashes only, never inputs. One approved vault write produces 4 container rows and 1 companion row. The triggers guard against mistakes, not against a same-user process.

## What these controls do not defend against

An unsandboxed process running as the same user can read the companion's secrets and every 0600 file, read in-memory tokens, bind the hook or companion socket while the companion is down, and drive the companion page with the owner's cookies. On WSL2 that includes Windows-side code. The controls protect against web pages, injected content, a compromised container, and sandboxed or repo-supplied code. Inherited gaps: the owner's Claude Code has no destructive-command guard, so Friday grants no shell tool; claude-mem redaction is off, so Friday redacts its own writes and never sends secrets to it.

## If the D27 fallback is taken: the lean runner on the host

D27 says the lean agent runs through the companion with the host login if A29 shows refresh needs write access; P4 widens that to the "refresh invisible" case. The design only notes that this "brings isolation back to SDK options and env switches and grows the companion" (ADR-018). Proposed requirements (P23, not decided; P4 depends on them):

- The lean loop runs in a separate host process, the lean runner, started by the companion. It is never the companion process itself.
- The runner has its own Claude Code config directory and an empty working directory, and no read access to the companion database, `host.secret`, `hook.secret`, `repos.toml` or either socket. A separate OS user is preferred; whether that user can use the owner's subscription login is unverified.
- Friday tools stay in the container; how the runner reaches them (over the channel or another socket) is open and must be designed before L4.
- The A11 isolation checks re-run on the host: the SDK init message lists only the `friday` MCP server and its tools; the baseline token count of an empty request; no new claude-mem observation after a request; no load of the owner's global hooks, plugins, instruction files or auto memory; transcripts only under the runner's config directory and purged by class (D17).
- Residual risks that change: untrusted content and model output are processed on the host. A compromised runner under the owner's uid could read the companion's secrets and defeat the container and companion split, which is why a separate uid is preferred. The container no longer holds the subscription credential.

## Proposed hardening (not decided)

- P18: the companion enforces the messaging gate (D24) and the allow-path gate (L12) itself, from a 0600 config file only the owner edits, and audits every change. A container setting alone cannot open either gate.
- P19: every `module_settings` change writes an audit row with the hashes of the old and the new value.
- P20: summaries and turns carry a `contains_run_result` flag (with their trust label), and the rule "no handoff once a run result is in the request's context" applies whenever a flagged row is in the context, not only within one request.
- P21: execute operations take only `{proposal_id}` ([api.md](api.md)).
- P22: bind the request bytes into the hook hello MAC (optional, low).

## Security finding ids

From the design's security reviews, each stated here so the set stands alone:

| Id | Statement |
|---|---|
| S-F1 | Both the hook helper and the companion check that the socket directory is owned by the user, has mode 0700 and is not a symlink before using it. |
| S-F2 | Headless runs skip the trust dialog, so `task` proposals show changes to trust files since the last approved run, and `ask` runs load no project settings, hooks or `.mcp.json`. |
| S-N1 | `repos.toml` is the only repo registry; Friday's own git calls are hardened and limited to `log`, `rev-parse` and `status --porcelain`. |
| S-N2 | No approve-capable credential exists outside the owner's browser session; the CLI is read-only. |
| S-N3 | Receiver-side messaging checks: leading `/`, `!`, `#`, `@` refused in agent drafts and escaped with an extra confirm for owner text; receiver permission mode shown; agent drafts only to `default`-mode sessions. |
| S-N4 | Inbox tokens are collected per session only: through a single-use `FRIDAY_RUN_ID` for Friday-started sessions, or the owner's `share-inbox` with a code confirmed in the dashboard. |
| S-N5 | Notification and tray text is fixed and generic, never titles, repo names, session text or work content. |
| S-N6 | Edits to hub `## Handoff` sections, hub frontmatter and system notes need a separate high-risk confirm, and claude-mem saves come from server templates (L13). |
| S-N7 | Provider tokens: one 0600 file per provider, read tokens in the container, write tokens only in the companion, incremental scopes; proposals made with external content in context carry a provenance banner. |
| S-N8 | Research URL safety: `http` and `https` only, every hostname resolved and refused if loopback, private or link-local, re-checked on every redirect; briefs pass the work-class check, the redactor and the secret scan. |
| S-N9 | Events carry ids, kinds and fixed labels, never content, and no event causes a model request, an execution, a handoff or a send. |
| S-N10 | Live widgets re-run only tools marked `read`, `idempotent` and `live_ok`, re-check module and work-source settings each run, at most once per minute per widget, never while the tab is hidden, and results never reach the model. |
| S-N11 | The core and status pill show only fixed labels the model cannot change; every tray and queue row shows a kind and a source chip. |

## Security reviews per layer

Security-sensitive layers get a security review in addition to code review: L6 (first side-effect path, companion confirm page), L7 (vault write path, work labelling and refusal), L10 (permission view, hook transport, handoff approvals, messaging, the companion), L12 (allow path, built code), L22 (a new network peer, untrusted content, a new state-changing route). Messaging (D24) and the permission view each stay behind a setting until their review passes.
