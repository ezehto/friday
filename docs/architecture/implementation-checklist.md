# Implementation checklist

Covers request section 19. This is a checklist, not a roadmap: what to settle and build, in dependency order, and what proves it. Current status: Milestone U (L0 to L2) is merged to `main`. L3 is next and waits for the owner's answers to the Proposed changes in [index.md](index.md).

## Before coding: decisions to finalise

- [ ] The owner approves this architecture set as the source of truth.
- [ ] The owner accepts or rejects each Proposed change still open in [index.md](index.md) (P1 to P23, and P32) and each Proposed ADR (ADR-019 to ADR-024). P24 to P27 were accepted on 2026-12-15, and P28 to P31 on 2026-12-16.
- [ ] Ratify the owner's 2026-11-20 answers recorded in the L3 plan: runtime image without Node (P3), the D27 "refresh invisible" case (P4), the companion socket directory variant (P5). Decide ADR file location (P1) and runbook location (P13).
- [ ] Start spikes A29 (a 24-hour credentials loop) and A25 (companion socket) first. Neither has run yet, and both sit on the L3 critical path: the runtime image, the companion mount and the lean agent login all depend on their results.
- [x] Spike A30 (a local model on this PC) reported on 2026-12-16 and the owner accepted it as a pass on two conditions, not as a clean pass (first load after a server start: 44.0 s against 30 s). See [the record](../guides/spike-a30-local-model-results.md). The conditions are carried by L22 below.
- [ ] Confirm Q1 of the design (the preview is the real frontend, not a throwaway). Milestone U was built that way and merged.
- [ ] Re-read the `claude-agent-sdk` docs against the version pinned in L3 (option names in the lean agent table are verified only as of 2026-11-20).
- [ ] Record pinned versions (uv, Python packages, CLI binary and checksum, base image digests) in the runbook at L3.

## Before L3 Task 1: amend the L3 plan

L3 plan amendment items. The plan is not edited by this set; each item is a change the plan needs before its task runs.

- [ ] Rename the Python `base` stage of Task 15. The existing Dockerfile already has a stage named `base` on its first line (the Node stage the preview uses), so a second `base` clashes. A name such as `py-base` keeps the preview stages unchanged.
- [ ] Settle the backend dev overlay (Task 15). `compose.dev.yaml` already exists with `name: friday-dev` and the `frontend-dev` service, and Task 15 says it creates that file. Choose a separate backend overlay file or an explicit project name for the backend dev stack, then settle the volume name (`friday-data` under which project) and the reset step, and update the `dev` target and `compose_lint` to match.
- [ ] Drop the local agent instructions file from Task 1's file list and commit lines. That file is local to this clone and is never committed.
- [ ] P1: ADR location. Task 17 creates `docs/adr/0001-...` to `0018-...`; under P1 the ADRs already exist in `docs/architecture/adr/`, so Task 17 links to them instead and the acceptance line "`ls docs/adr` shows 18 files" is replaced.
- [ ] P8, if accepted: the pre-migration backup step in Task 4 (migrations) and `make backup` in Task 15.
- [ ] P13: runbook at `docs/guides/runbook.md` in Tasks 1 and 17.
- [ ] P15: logging driver options on the `friday` service in Task 15, checked by `compose_lint`.
- [ ] P16: the filesystem-type allowlist in Task 3, if accepted (the plan already has it; the design does not).
- [ ] P17: the purge commands on the CLI socket (Task 14 builds the socket).
- [ ] Rename "Spike S1" and "Spike S2" to "Spike A29" and "Spike A25" throughout, so they cannot be confused with scenarios S1 and S2.

## Design first (spikes whose results shape later layers)

These need no UI and can run on the host in parallel with other work. Each records pass or fail with evidence and, on fail, its named fallback.

| Spike | Assumption | Layer | Pass | Fallback |
|---|---|---|---|---|
| Credentials mount | A29 | L3, first | lean calls work for 24 hours across a host-side refresh with a read-only mount; host login untouched | lean agent through the companion with the host login (D27); then `claude setup-token` |
| Companion socket | A25 | L3 | the socket works through a bind mount that survives a companion restart; loopback to host services fails from the container; clock skew under 5 s | directory mount (Q3 variant); then TCP over `host.docker.internal` with HMAC and a pinned TLS certificate; then Docker Engine in the distro |
| Isolation and spawn | A2, A6, A11, A28 | L4 | isolation evidence holds; spawn plus first token at or under 1.5 s p50 | fix the config directory before L6; warm `ClaudeSDKClient` per conversation (ADR-11 redesign, within the limits of ADR-011's amendment) |
| Bridge | A12 to A22, A26, A27 | L5 | each verified in the runbook | the fallback named per assumption below |
| Nested delegation | A1 | L9, first | a second `query()` runs from inside a tool handler | no delegation in the MVP |
| Local model | A30 | done 2026-12-16; accepted as a conditional pass ([record](../guides/spike-a30-local-model-results.md)) | `ollama ps` shows 100% GPU at 16K with the desktop running (first remedy: a text-only build); at least 18 of 20 synthetic prompts with about 10 Friday-shaped tools give a correct tool choice with valid arguments and no call printed as text; 10 of 10 schema-bound outputs (one retry allowed, thinking on and off); 12,000-token prompt: warm first token at most 5 s at p50, cold at most 30 s; multi-turn tool run at most 60 s at p50 and none over 120 s; cold summary (1,500 input and 400 output tokens) under 25 s, otherwise preload the model at request start; `work-historian`-shaped run with a synthetic large read under its 60 s limit, otherwise that role stays on Claude; an oversized prompt gives an error, never a silent cut; image runs as non-root with writable paths listed for a read-only root (hard pass, D19). Missing the cold-summary or `work-historian` limit, with its fallback, does not fail A30. Details: [assessment](../specs/2026-12-15-friday-model-provider-assessment.md), section 10, phase 0 | if the first model fails after the text-only remedy, try the second candidate. If both fail, build the contract and gate (ADR-025, ADR-026) only, leave the Ollama layer unstarted, and revisit on new hardware or a new small model. If GPU access or non-root fails, stop and ask the owner. Outcome: candidate 1 passed with two conditions (preload when the stack starts; retest the first load in L22), so the fallback was not used |
| Voice benchmark | (L11) | L11, first | targets recorded from the benchmark | Piper; ADR-8 trigger |

## What the MVP must implement, in dependency order

| Layer | Must implement | Depends on | Proof |
|---|---|---|---|
| L3 backend foundation | Python tooling; settings; JSON logging; `/data` check; SQLite with migration 0001 and the append-only audit; trace recorder; Host, Origin, `Sec-Fetch-Site`, CSRF and CSP; one-time login; companion channel (HMAC, nonce, 30 s window), `health` and `version`; companion confirm page with its own login; container host client; login probe; SDK startup check; read-only CLI socket; runtime image and `friday` service; compose lint; backend CI; ADR files | L0; A25 and A29 results | the L3 acceptance list (the L3 plan's acceptance table) |
| L4 lean core loop | `AgentRuntime` as the provider-neutral contract (ADR-025) with `ClaudeSdkRuntime` and `ScriptedRuntime`, one contract test suite run by every runtime and Claude failures classified into fixed kinds; role resolver and per-request snapshot (ADR-026); full `provider:model` value in `traces.model` (P27); orchestrator and per-conversation queue; context assembly with class and trust; `haiku` summary; main prompt; isolation options; event bus; `/ws/session`; `POST /api/messages`; `GET /api/state`; `friday chat`, `friday trace`; usage capture; `retention_task`; migration 0002 | L3; the A29 result is an input to the contract | 6-turn context test; traces with tokens and latency; A2, A6, A11, A28 answered; S16, S41; no SDK import outside `core/runtime/`; a conversation alternates between two scripted runtimes and keeps its context; a live check classifies an expired login and an unreachable provider correctly |
| L5 bridge spikes | the spikes above in a throwaway repo; `make contract` | L4 | runbook records; fallbacks written into the bridge docs |
| L6 registry and approvals | manifest, registry, execution wrapper as the authoritative tool gate (ADR-025) with `can_use_tool` as an extra layer, proposals with preview, execute, verify, compare-and-set and hash; minimal Approvals page; companion `proposal_register` and confirm; outcome recorder; demo module; budget tests; schema-token measurement | L4, A6 decided | S10 (with the SDK gates disabled in a test), S14, S37, S39; approval tests pass unchanged on a second scripted runtime; security review |
| L7 knowledge | `vault_fs`; companion `is_work`, `hub_for`, `vault_scan`, `vault_write`, claude-mem proxy; work-sources setting; work-to-Personal refusal; per-class retention; knowledge and memory tools; `draft_note`, `propose_note`; staleness and duplicate check | L6; possibly a vault tooling change (A9) | S5, S8, S11, S17; A3, A4, A9 in `make contract`; security review |
| L8 dashboard wiring | Pydantic models from `schema/`; server normalization, validator and recipes; board store and tools; stamps; links; `alert` widget and tray; `WsTransport`; core and status pill on real events; `make samples`; the golden mock check; nullable cost and cache figures in the Traces view and its mock schema (P27); mocks replaced view by view | L2, L7 | S6 live 5 of 5, S7, S13, S15; Playwright CLI headless |
| L9 local modules | projects (hubs, work_state, git, `project_status`, `work_timeline`, `work-historian`, `standup`); career; daily_focus; A1 spike then `delegate`; cost views and widget; eval set and baseline | L7, L8, A7 | S1 to S4, S35, S36; eval set passes. Milestone A complete |
| L22 local models (post-MVP by scope; built after L9, before L10) | `OllamaRuntime` (ADR-027) with its context profile, pre-check and marker neutralisation; `ollama` compose profile, pull target and runbook (P29); `providers` health row; role picker and Retry on local with `retry_of`, the chain rules and failure fields in frames (P30); preload when the stack starts and a retest of the first load after a server start (A30 conditions) | L9, the L4 contract (ADR-025), the L6 wrapper gate; the picker also needs P9 (ADR-020, undecided) | with the profile off, Friday behaves as before and no local control shows, and handoffs ignore the role mapping; the contract suite passes against a faked Ollama in CI and the real one in `make contract`; a switch applies to the next request and a running request keeps its model, delegation and summary; a retry after a failed run with one proposal creates no second proposal, a double click creates one retry, and a retry is refused when a newer request exists; S6 passes 5 of 5 on the local model before the picker and button ship; requests to Ollama carry no credential and `compose_lint` fails a published port; the model is preloaded when the stack starts and the first load after a server start is retested against the 30 s limit and a load still over 30 s goes back to the owner; `ollama ps` shows 100% GPU; a local answer carries the server-set "local" label on the reply and in Traces; a test shows an empty reply that ends with `length` is a failed turn; the closing step is the phase 4 eval (the 20-prompt set per role on both providers, recorded with the model digest and the Ollama version, reporting pass rate, widget correctness, latency and tokens side by side, with a check of the values in structured output because schema validation alone does not catch wrong values), before any default changes; code review and security review |
| L10 bridge | before starting: S-N1 (one repo registry), S-N2 (no approve-capable credential outside the browser) and S-N3 (receiver-side messaging checks), stated in [security.md](security.md). 8a runs; 8b sessions view and hooks (owner installs, D20); 8c messaging behind its gate (D24); 8d permission view, deny only (D14) | L5 results, L9, the owner's hook install | S18 to S34, S40; security and design reviews; S23 and S27 also run on the local model once L22 exists |
| L11 voice | benchmark first; protocols; Moonshine and Kokoro providers; `/ws/voice`; AudioWorklet; push-to-talk; disabled state; voice spans | L8, L10 | S12; latency target from the benchmark; no voice path approves. MVP complete |

## What can wait

Everything in the post-MVP layers (L12 to L21) and the "safe to defer" list in [mvp-and-future.md](mvp-and-future.md). Nothing in those layers may be built early: one layer at a time, and no layer builds what a later layer owns. One exception, P31 (confirmed on 2026-12-16 after spike A30): layer L22 "Local models" is built after L9 and before L10, outside both milestones' acceptance.

## Dependencies between components

```mermaid
flowchart LR
  L0["L0 to L2 preview: done"] --> L8["L8 dashboard wiring"]
  L3["L3 backend foundation"] --> L4["L4 lean core loop"]
  L4 --> L5["L5 bridge spikes"]
  L4 --> L6["L6 registry and approvals"]
  L6 --> L7["L7 knowledge"]
  L7 --> L8
  L7 --> L9["L9 local modules"]
  L8 --> L9
  L5 --> L10["L10 Claude Code bridge"]
  L9 --> L10
  L9 --> L22["L22 local models"]
  L10 --> L11["L11 voice"]
  L8 --> L11
```

Component-level dependencies that cross layers:

- Every host-touching feature needs the companion channel (L3) and `proposal_register` with the confirm page (L6).
- Every write needs the approval service (L6) and the audit log (L3).
- Data-class labels must exist before any work content is stored (L4 working memory, L7 retrieval).
- Widgets need the `schema/` contract (built) and the server validator (L8).
- The bridge needs `repos.toml` and the hook helper (L10), and the owner's own hook install (D20).

## Assumptions to resolve (A1 to A30)

| Id | Assumption | Checked in | Fallback |
|---|---|---|---|
| A1 | the SDK can run a second `query()` from inside a tool handler | L9 spike | no delegation in the MVP |
| A2 | per-message usage on assistant messages | L4 | per-request usage only (fallback from the L3 plan) |
| A3 | claude-mem routes return stable JSON | L7, `make contract` | contract check fails before users do (fallback from the L3 plan) |
| A4 | claude-mem records carry a classifiable project field | L7 | unclassifiable records are work |
| A5 | SQLite on the named volume is safe (not drvfs) | L3 startup check | refuse to start (fallback from the L3 plan) |
| A6 | one `query()` costs well under 1.5 s at p50 | L4, before L6 | warm client per conversation, as a disposable cache with SQLite the source of truth (ADR-011 amendment) |
| A7 | the career roadmap has a parseable week and skill structure | L9 | |
| A8 | `vault_git.py` staging rules (verified 2026-11-20) | L7 | |
| A9 | templates render without the interactive command | L7 | add the verb in the vault tooling repo (D7) |
| A10 | Jira connects to the Atlassian v2 MCP endpoint directly | L14 | owner may correct |
| A11 | lean agent isolation from the owner's plugins and hooks | L4 evidence | fix before L6 |
| A12 | inbox socket format, runtime directory, peer credentials | L5 | no live messaging; continue by fork |
| A13 | PermissionRequest hold behaviour | L5 | show waiting status without deny |
| A14 | a live reply can be followed from Stop and Notification and status | L5 | status only |
| A15 | fields of SDK `list_sessions()` | L5 | recent sessions from the hook-event log |
| A16 | full-setup runs record into claude-mem | L5 | outcomes only through vault proposals until L13 |
| A17 | `claude --bg` flags, stdin prompt, `claude logs`, usage, SDK fork options | L5 | `-p --resume <id> --fork-session`; usage unavailable |
| A18 | command hooks of every session kind reach the Unix socket | L5 | no hook feed; poll only; Permissions view off |
| A19 | an `ask` run is read-only despite the owner's allow rules | L5 | no `ask` runs; `task` in `default` mode |
| A20 | the background session id is learnable from `claude --bg` output | L5 | match by cwd and `startedAt` within 10 s; else `unlinked` |
| A21 | a launch environment variable reaches the session's hooks | L5 | the owner runs `share-inbox` in Friday-started sessions too |
| A22 | permission rules deny edits to trust paths in `acceptEdits` | L5 | no `acceptEdits`; `default` mode only |
| A23 | vault hubs carry risks and milestones | L9 | fields stay empty; never invented |
| A24 | the SDK can interrupt a running query | when the budget trigger fires | lower `max_turns` only |
| A25 | the companion socket works through a Docker Desktop bind mount; no host-loopback reach | L3 spike | see the spike table |
| A26 | `claude stop <id>` stops a background session cleanly | L5 | `cancel_requested`; the owner stops it |
| A27 | `setting_sources=["user"]` with a strict empty MCP config loads no project settings | L5 | no `ask` runs |
| A28 | the container CLI keeps all state in its config directory; a persistence switch exists | L4 | retention purges the transcripts it finds |
| A29 | the subscription login works from a read-only mounted credentials file | L3 spike, first | D27 |
| A30 | a local model on this PC is useful: fully on the GPU at 16K beside the desktop, reliable tool calls, answers within the time limits, non-root image | spike, done 2026-12-16; accepted as a pass on two conditions | if both candidate models fail, build the contract and gate only and leave the Ollama layer unstarted (spike table above) |

## Acceptance scenarios (S1 to S44)

All synthetic. Grouped by the layer that first must pass them.

| Ids | Scenario | Layer |
|---|---|---|
| S1 to S4 | focus today; project blockers with staleness; last week via `work-historian`; career progress stamped with the roadmap HEAD | L9 |
| S5 | record a decision: duplicate check, scan, proposal, one staging file, `write-note --new`, verify, `index`, 4 audit rows | L7 |
| S6 | live injection from a vault note (5 of 5 runs) | L8 |
| S7 | `<script>` and `javascript:` in a claude-mem record render as text, link dropped | L8 |
| S8 | claude-mem down: answer from the vault, adapter degraded | L7 |
| S9 | plan limit or expired login: clear message, no retry loop | L4 |
| S10 | tool not exposed: refused by the execution wrapper on every runtime, traced | L6 |
| S11 | work sources off: no work content anywhere | L7 |
| S12 | push-to-talk with fake STT and TTS | L11 |
| S13 | alias and trimming in `board_show` | L8 |
| S14 | approval without CSRF, with a wrong hash, or twice | L6 |
| S15 | `board_remove` on an older widget refused | L8 |
| S16 | injected text in the summary; the next request waits for it | L4 |
| S17 | mixed work and personal request; Personal-folder note refused | L7 |
| S18 | `task` and `ask` handoffs; allowlist and realpath refusals | L10 |
| S19 | waiting session shown with class and attach hint | L10 |
| S20 | no allow control or route in the MVP | L10 |
| S21 | deny with confirm and hash; silence prints nothing | L10 |
| S22 | Friday down during a permission request (contract) | L10 |
| S23, S24 | live injection through a run excerpt; chaining through the summary | L10 |
| S25 | bad hook secret, unknown session or lean-run session dropped | L10 |
| S26 | deny POST from another origin or without CSRF | L10 |
| S27 | knowledge question answered without a handoff | L10 (routing eval) |
| S28 | `ask` run denies web fetch, Bash, edit, MCP | L10 |
| S29 | `.mcp.json` change shown before the click | L10 |
| S30 | invalid session id; brief starting with `--` | L10 |
| S31 | hidden characters and homoglyphs made visible | L10 |
| S32 | messaging socket or peer mismatch refused | L10 |
| S33 | work-class handoff into a personal or public repo refused | L10 |
| S34 | restart during a background run and an `ask` run | L10 |
| S35 | "What should I learn next?" | L9 |
| S36 | standup without Jira | L9 |
| S37 | compromised container calls a host execute without confirm | L6 |
| S38 | channel request with a bad HMAC, reused nonce or old timestamp | L3 |
| S39 | CLI tries a state change | L6 (L3 for the socket) |
| S40 | messaging draft rules | L10 |
| S41 | no event causes a side effect | L4 |
| S42 to S44 | preview scenarios, mock validation, preview banners | L2 (done) |

Security finding ids S-F1, S-F2 and S-N1 to S-N11 are each stated in one line in [security.md](security.md), "Security finding ids".
