# API and communication

Covers request section 9. One session protocol serves every interface: HTTP routes for actions, `/ws/session` for events, `/ws/voice` for audio. A future interface (a mobile page, a chat-app bridge, a launcher) is another client of the same protocol, never a separate agent path, and gets no approve-capable credential.

## Interfaces and boundaries

| Interface | Kind | Callers | Auth |
|---|---|---|---|
| Backend HTTP on `127.0.0.1:8740` | external (browser) | the owner's browser | session cookie `friday_session`, synchronizer CSRF token in the `X-CSRF-Token` header, `Origin`, `Sec-Fetch-Site`, `Host` checks |
| `/ws/session` | external (browser), server to client events | the dashboard | the same cookie; Origin checked on upgrade |
| `/ws/voice` | external (browser), audio | the dashboard push-to-talk | the same cookie; Origin checked on upgrade |
| Companion confirm page on `127.0.0.1:8741` | external (browser) | the owner's browser | its own cookie `friday_host_session`, its own CSRF token, Origin `http://127.0.0.1:8741` only |
| Companion channel | internal, container to host | `host_client` in the container | HMAC per request, nonce, timestamp |
| Hook socket | internal, Claude Code hooks to host | `friday-hook` | nonce plus HMAC proof of the hook secret |
| CLI socket `/run/friday/cli.sock` | internal, container-local | `friday` CLI via `docker compose exec` | file mode 0600 in a 0700 directory; read-only operations only |
| In-process event bus | internal | backend services | in-process only |
| Model provider | external, outbound | the lean agent's CLI | the owner's subscription login |
| `ollama` container (L22, planned) | internal, container to container | `OllamaRuntime` | internal network only; no credential, no published port (ADR-027) |

## HTTP routes

All state-changing routes need the session cookie, the synchronizer CSRF token, a same-origin `Origin` and `Sec-Fetch-Site: same-origin`. Every request checks `Host` against `127.0.0.1:8740` and `localhost:8740`. No CORS headers. Every response carries `Content-Security-Policy: default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'`, `Referrer-Policy: no-referrer` and `X-Content-Type-Options: nosniff` (L3 plan).

| Route | Purpose | Layer |
|---|---|---|
| `GET /health` | liveness for the compose healthcheck, no auth, `{status, version}` only | L3 |
| `GET /login` | static login page that reads the URL fragment | L3 |
| `POST /api/login` | exchange the one-time login token for the session cookie; returns the CSRF token | L3 |
| `GET /api/csrf` | the session's CSRF token after a reload | L3 |
| `GET /api/health` | full health: `status`, `version`, `db`, `sdk_login`, `sdk_login_checked_at`, `login_expires_at`, `companion`, `claude_mem` (L7), `voice` (L11), `providers` (L22, a list with each provider's state) | L3 |
| `GET /api/state` | board, pending approvals, runs, sessions and tray counts after a reconnect | L4 |
| `POST /api/messages` | send a chat message (starts a request) | L4 |
| Retry-on-local route (path set in L22) | retry a failed Claude request on the local model; names the failed request; owner action only, with the chain rules in [tasks-and-workflows.md](tasks-and-workflows.md) | L22 |
| Role-mapping route (path set in L22; needs P9) | the role picker's setting; owner only; the audit row needs P19 (Proposed) | L22 |
| `POST /api/proposals/{id}/approve`, `POST /api/proposals/{id}/reject` | container-only proposals, with `args_sha256` | L6 |
| `POST /api/proposals/{id}/confirm-link` | returns the companion confirm URL for a host action | L6 |
| `POST /api/permissions/{request_id}/deny` | opens the companion confirm for a deny; no allow route exists in the MVP | L10 |
| `POST /api/runs/{run_id}/cancel` | opens the companion confirm for `claude stop` | L10 |
| `POST /api/sessions/{session_id}/messages` | opens the companion confirm for an owner-typed message | L10 |

Request and response conventions: JSON bodies; errors as `{"error": "<code>"}` with fixed codes (`bad_host` 400, `bad_origin` 403, `bad_fetch_site` 403, `no_session` 401, `bad_csrf` 403, `invalid_token` 401, per the L3 plan). Route paths for the Modules view's settings and for widget close are not named by the design and are set in L8.

Approve request (L6): the body carries the `args_sha256` shown in the rendered preview; the executor refuses a mismatch; a second approve executes nothing (S14).

## `/ws/session` envelope

Every frame is one JSON object with `v` (protocol version, 1), `type`, `id` (a sortable unique id), `ts` and `data`. The contract is `schema/frames/server-frame.schema.json`.

| Direction | `type` | Content |
|---|---|---|
| server to client | `event` | `name` (one of the event names below) and `data` with ids, kinds, fixed labels and the small fields a view needs, never tool content beyond what a widget already validated |
| server to client | `error` | `data.code`, lowercase letters and underscores (the frame schema). From L4 the codes include the failure kinds `plan_limit`, `login_expired`, `overloaded`, `unreachable`, `model_missing` and `context_too_long` (ADR-025); per-request failure fields on `request.finished` (a fixed kind and whether a retry on local is possible) are added in L22 (P30) to `schema/frames/` and the generated types |
| server to client | `ack` | acknowledges a client frame |
| client to server | `hello` | resume from the last event id |
| client to server | `ping` | keepalive |

Client event names: `message.delta`, `message.done`, `request.started`, `request.finished`, `board.updated`, `approval.created`, `approval.updated`, `run.updated`, `session.updated`, `permission.pending`, `permission.resolved`, `session_message.sent`, `research.finished`, `alert.raised`.

No action of any kind travels over the WebSocket. Chat text goes through `POST /api/messages`. A subscriber whose bounded queue (1,000 events) overflows is disconnected; the client reloads with `GET /api/state` and subscribes again.

## `/ws/voice`

Binary PCM16 16 kHz mono up while the button is held; JSON transcript events (partial, final, end_of_turn) and TTS audio chunks in a declared format down. Releasing the button ends the turn, so no VAD in the MVP.

## Widget and block wire format

The model calls `board_show(type, title?, ...fields)`. The server normalizes (aliases, trimming), validates against the `schema/` contract and the field caps, stores the widget, runs the recipe and publishes blocks. The page never receives a widget, only a widget envelope with blocks (`schema/envelope.schema.json`):

```json
{"widget_id": "w3", "source": "claude-mem, git", "as_of": "2026-11-20T08:14:00Z",
 "data_class": "personal", "title": "Last week",
 "blocks": [{"kind": "timeline", "items": [{"when": "Mon", "title": "Webhooks", "detail": "retry fix", "tone": "good"}]}]}
```

The server sets `source`, `as_of` and `data_class` from the tool calls in the request; the model cannot. `schema/` is the single contract for both sides: TypeScript types are generated from it today, Pydantic models from L8 (versions of the generators unverified).

Blocks are a closed set: value, chart (line, bar, area, donut), table, rows, meter, timeline, chips, text, facts, alert, and for the later packs person and kanban. The `log` variant of `rows` (time, monospace line, tone) is defined in the built `schema/blocks/rows.schema.json`. A `quote` block is named in the design but has no planned widget, so it is excluded from the MVP and has no schema file.

Validation rules. The `schema/*.json` files hold the per-field caps and types and are the enforcing artefact on both sides; the server validator adds the normalization in front of them.

| Rule | Value |
|---|---|
| Character caps | title 80, label 60, value 40, text 400 characters (counted as code points), trimmed with an ellipsis, not rejected |
| Count caps | 12 widgets per board, 5 series per chart, 500 points per series, 50 table rows, 8 table columns |
| Near misses (aliases with one obvious meaning) | `kpi` and `metric` to `stat`; `todo` and `tasks` to `task_list`; `progress_bar` to `progress`; tone `warning` to `attention`, `success` to `good`, `error` to `bad` |
| Strict otherwise | an unknown type, a missing required field or a wrong field type fails with a message naming the widget and the field, for example `widget w4 (project_status): field 'blockers' must be a list of strings, got a string` |
| Text hygiene | strip emoji and control characters, collapse whitespace, draw everything as text |
| Links | kept only for `http` and `https`; the page always shows the full domain next to the link text; anything else becomes plain text |
| Stamps | `source`, `as_of` and `data_class` come from the request's tool calls; a widget with no source tool call is marked sample, or refused if it claims real data |
| Never | show an unvalidated widget |

## Events (in-process bus, ADR-16)

Typed events on bounded asyncio queues (1,000 per subscriber), delivered in order per subscriber, not persisted.

| Event | Published by | Subscribers |
|---|---|---|
| `request.started`, `request.finished` | orchestrator | trace recorder, outcome recorder, broadcaster |
| `message.delta`, `message.done` | orchestrator | broadcaster |
| `board.updated` | widget service | broadcaster |
| `approval.created`, `approval.updated`, `proposal.executed`, `proposal.verified` | approval service | broadcaster, task-state updater, audit writer, outcome recorder |
| `run.updated` | bridge | broadcaster, task-state updater, run-finish replier |
| `session.updated`, `session_message.sent` | bridge | broadcaster |
| `permission.pending`, `permission.resolved` | bridge | the Permissions view only, never conversation memory |
| `research.finished` | research job | broadcaster, task-state updater |
| `summary.written` | context service | orchestrator queue (releases the next request) |
| `adapter.degraded`, `alert.raised` | adapters, trace thresholds, bridge | alert widget, tray, broadcaster |

Invariant (S-N9): event payloads carry ids, kinds and fixed labels, never content. (The owner-clicked retry on local, L22, is an owner action and not an event, so this still holds.) No subscriber starts a model request, an execution, a handoff or a send because of an event. The run-finish replier writes a fixed-format line and draws a widget; it calls no model.

## Service-to-service authentication

### Container to companion channel

- Transport: the Unix socket in the companion's state directory, bind-mounted into the container at `/run/friday-host/host.sock` (A25). The container runs as the owner's uid and gid so the socket can keep mode 0600. If A25 shows only a directory mount survives a companion restart, the L3 plan's owner answer uses a dedicated directory holding only `host.sock` (see Proposed changes in [index.md](index.md)).
- Request: one JSON line with `v`, `op`, `args`, `nonce`, `ts` and `mac = HMAC-SHA256(host_key, op || args || nonce || ts)`. The L3 plan fixes the byte form: `op`, canonical JSON of `args` (sorted keys, no spaces), `nonce` and `ts` joined by newlines; nonce 32 hex characters; at most 65,536 bytes per line.
- Refusals: a bad MAC, a reused nonce, a timestamp more than 30 s away, an unknown operation. Error codes: `bad_request`, `bad_mac`, `stale`, `replay`, `unknown_op`, `too_large`, `bad_key`.
- Key: 64 hex characters; a compose secret in the container, a 0600 file on the host, the two copies compared at companion start.
- One request per connection.

Companion operations (typed and versioned):

| Operation | Kind | Layer |
|---|---|---|
| `health`, `version` | read | L3 |
| `is_work(path)`, `hub_for(path)` | read | L7 |
| `vault_scan(text)` | read (secret scan of a draft) | L7 |
| `mem_search`, `mem_timeline`, `mem_get`, `mem_health` | read, claude-mem proxy over fixed routes | L7 |
| `work_state_read` | read | L9 |
| `git_log`, `git_rev_parse`, `git_status` (repo key) | read, hardened git | L9 |
| `agents_list`, `run_logs(run_id)`, `events_subscribe` | read | L10 |
| `proposal_register(op, args)` | registers a host action; returns its id and hash | L6 |
| `vault_write`, `run_start`, `run_continue`, `run_cancel`, `session_send`, `permission_deny` | execute, only for a proposal the owner confirmed on the companion page | L7 (vault), L10 (others) |
| `mem_save` | execute, confirmed | L13 |

There is no generic operation: no "run command", no arbitrary path.

Proposed (P21, not decided): every execute operation takes only `{proposal_id}` from the container and runs the arguments the companion stored at `proposal_register`. The trigger is the owner's POST on the confirm page, which moves the row in `host.sqlite3` from `pending` to `executing` with one compare-and-set that also checks expiry. The design already says the companion executes only the arguments whose hash it showed; this makes the operation signature match.

### Hook helper to companion

`friday-hook` connects to the hook socket in a 0700 directory, checks owner, mode and symlink state, sends a fresh nonce, the raw request bytes and `HMAC-SHA256(secret, "hello" || nonce)`; it never sends the secret. Replies are bound with `HMAC-SHA256(secret, nonce || request_sha256 || decision || message)`. No hook uses HTTP (ADR-15). Proposed (P22, optional, low priority): include the hash of the raw request bytes in the hello MAC, so the first message is bound to its content as well as to the nonce.

### CLI to backend

The CLI is read-only (S-N2): inside the container it talks to `/run/friday/cli.sock` and serves reads (traces, reports, lists), chat requests and the login-URL command. It holds no credential. Approve, reject, deny, send, cancel and handoff execution are accepted only from the owner's browser, and host actions only from the companion page (S39).

## Diagram: interfaces

```mermaid
flowchart LR
  Browser["Browser"] -->|"HTTP actions"| API["Backend routes"]
  API -->|"/ws/session events"| Browser
  Browser -->|"/ws/voice audio"| VoiceWS["Voice socket"]
  CLI["friday CLI"] -->|"cli.sock, read-only"| API
  API --> Bus["Event bus"]
  Bus --> API
  API -->|"host.sock, HMAC"| Comp["Companion channel"]
  Hook["friday-hook"] -->|"hook.sock, HMAC"| Comp
  Browser -->|"confirm, own login"| Page["Companion confirm page"]
  Page --> Comp
```
