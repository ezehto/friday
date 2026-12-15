# Repository structure

Covers request section 13. Friday is its own git repository (D6), public (D8). The tree below combines what exists today (after Milestone U) with the design's planned structure (design section 26) and the L3 plan. Status: "built" exists on `main`; "L<n>" is the layer that creates it; "planned" means named by the design without a fixed layer.

## Top level

| Path | Responsibility | Status |
|---|---|---|
| `README.md` | developer entry point: status, quick start, dev loop, layout, rules, ports | built |
| `LICENSE` | MIT | built |
| `.gitignore`, `.gitattributes`, `.dockerignore` | ignore rules (including `docs/design-references/`, `secrets/`, `*.env`, data directories, the private mock overlay), line endings, build context | built |
| `.pre-commit-config.yaml` | gitleaks secret scan and the private-overlay guard; ruff hooks from L3 | built |
| `.github/workflows/ci.yml` | CI jobs ([deployment.md](deployment.md)) | built (frontend); L3 (backend) |
| `Dockerfile` | multi-stage: `base`, `dev`, `spa-build`, `preview` today; `cli`, backend `base`, `runtime`, `test` from L3 | built; L3 |
| `compose.yaml` | `preview` service today; `friday` service, volumes, secret, socket mount from L3 | built; L3 |
| `compose.dev.yaml` | `frontend-dev` today; dev overlay for `friday` from L3 | built; L3 |
| `Makefile` | preview and frontend targets today; backend targets from L3 | built; L3 |
| `pyproject.toml`, `uv.lock` | one project with two packages, `friday` and `friday_host`; ruff, mypy strict, pytest | L3 |
| `schema/` | the block, widget, envelope and frame JSON Schema (draft 2020-12): the single contract between frontend and server | built |
| `scripts/` | repo scripts: the private-overlay check today; `compose_lint.py` from L3 | built; L3 |
| `hooks/` | `friday-hook` (stdlib Python), copied to an absolute path by `friday-host hooks install-helper` | L10 |
| `prompts/` | `main.md` (lean system prompt), `summary.md` | L4 |
| `src/friday/` | the backend, runs in the container | L3 onward |
| `src/friday_host/` | the companion, runs on the host as the owner | L3 onward |
| `tests/` | backend and companion tests, synthetic fixtures, evals | L3 onward |
| `frontend/` | the React SPA, its tests, e2e smoke and scripts | built |
| `docs/` | documentation (below) | built |

## `schema/` (built)

| Path | Responsibility |
|---|---|
| `schema/version.json` | schema version (`1.0.0`) |
| `schema/common.schema.json` | shared definitions (data class, tone and others) |
| `schema/envelope.schema.json` | the widget envelope the page receives (`widget_id`, `source`, `as_of`, `data_class`, `title`, `blocks`) |
| `schema/friday.schema.json` | top-level schema bundle |
| `schema/blocks/` | one file per block kind: alert, chart, chips, facts, kanban, meter, person, rows, table, text, timeline, value, plus the block union |
| `schema/widgets/` | one file per widget type, MVP and later packs (Jira, calendar), plus the widget union |
| `schema/frames/` | the `/ws/session` server frame |
| `schema/examples/` | example envelopes |

## `frontend/` (built in Milestone U, except where marked)

| Path | Responsibility |
|---|---|
| `frontend/package.json`, `package-lock.json`, `vite.config.ts`, `tsconfig.json`, `eslint.config.js`, `index.html` | toolchain |
| `frontend/scripts/` | `gen-types.mjs` (types from `schema/`), `check-hex.mjs` (no raw hex outside tokens), `check-dashes.mjs` (no em or en dashes) |
| `frontend/src/main.tsx`, `app.tsx`, `router.ts`, `store.ts` | entry, app shell, hash router, the small event-fed store |
| `frontend/src/blocks/` | renderers for the closed block set, the block boundary and chart math |
| `frontend/src/widgets/` | the widget panel that holds blocks inside the HUD frame |
| `frontend/src/chrome/` | core, core states, top bar, tray, HUD frame, background, status pill, chat line, motion setting, fixed text |
| `frontend/src/views/` | Board, Approvals, Traces, Sessions, Permissions, StyleGuide, preview banner, scenario switcher, empty state, helpers |
| `frontend/src/transport/` | `SessionTransport` types and `MockTransport`; `WsTransport` from L8 |
| `frontend/src/mocks/` | synthetic scenarios, views and samples for the preview, the mock schema; `local/` is a git-ignored private overlay that is never committed |
| `frontend/src/generated/` | TypeScript types generated from `schema/`; never edited by hand |
| `frontend/src/lib/` | formatting, motion and text-safety helpers |
| `frontend/src/styles/` | `tokens.css` (the only place for colour values), base CSS, contrast helpers |
| `frontend/tests/` | vitest specs |
| `frontend/e2e/` | Playwright CLI smoke script |
| `frontend/src/views/Modules.tsx` | Modules view (not built yet, L8) |
| `frontend/src/voice/` | `ptt.ts`, `pcm-worklet.js` (not built yet, L11) |

## `src/friday/` (backend, from L3)

| Path | Responsibility | Layer |
|---|---|---|
| `__main__.py` | Typer CLI (read-only): `serve`, `login-url`; later `chat`, `trace`, `report`, `approvals list`, `traces purge`, `conversations purge`, `models fetch` | L3, L4 onward |
| `config.py`, `log.py` | pydantic-settings with the `FRIDAY_` prefix; structlog JSON logging | L3 |
| `api/` | `app.py`, `websec.py`, `auth.py`, `routes_*.py`, `cli_socket.py`, static login page; `ws_session.py` (L4), `ws_voice.py` (L11) | L3 onward |
| `core/orchestrator.py` | queue, context assembly, request lifecycle | L4 |
| `core/runtime/` | `AgentRuntime` protocol, `claude_sdk.py` (all SDK use lives here), `scripted.py`, login probe | L3, L4 |
| `core/runtime/ollama.py` | `OllamaRuntime`: native `/api/chat` over `httpx`, Friday's own tool loop, context pre-check (ADR-027; planned) | L22 |
| `core/registry/` | `manifest.py`, `registry.py`, `execute.py` | L6 |
| `core/approvals/` | proposal models and service | L6 |
| `core/widgets/` | blocks, validator, aliases, board | L8 |
| `core/context/` | summary, task state, budgets | L4 |
| `core/events.py` | in-process event bus | L4 |
| `core/outcomes.py` | workflow outcome recorder | L6 |
| `core/retention.py` | `retention_task` | L4 |
| `core/tracing/` | spans, usage, reports | L3 onward |
| `core/security/` | data class, paths, web auth, channel wire format; redactor and envelope (L4) | L3 onward |
| `core/health.py`, `core/clock.py`, `core/jsontypes.py` | health service and shared helpers (L3 plan) | L3 |
| `storage/` | `datapath.py`, `db.py`, `migrations/0001_init.sql`, ... | L3 |
| `adapters/` | `host_client.py` (L3), `vault_fs.py` (L7), `career_fs.py` (L9) | L3 onward |
| `modules/` | `__init__.py` (`MODULES = [...]`), `_template/`, `demo/` (L6), `knowledge/` (L7), `projects/`, `career/`, `daily_focus/` (L9), `claude_code/` (L10) | L6 onward |
| `voice/` | `protocols.py`, `moonshine.py`, `kokoro.py`, `piper.py`, `session.py` | L11 |

## `src/friday_host/` (companion, from L3)

| Path | Responsibility | Layer |
|---|---|---|
| `__main__.py` | `serve`, `login-url`; later `repos add`, `hooks install-helper`, `hooks print` | L3, L10 |
| `config.py`, `secrets.py` | host paths and key files | L3 |
| `channel.py` | Unix socket server, HMAC check, dispatch of typed operations | L3 |
| `confirm/` | confirm page, its login and CSRF, preview renderer | L3, L6 |
| `ops/` | `system.py` (health, version) in L3; then `vault.py`, `mem_proxy.py` (L7), `git.py` (L9), `agents.py`, `runs.py`, `messaging.py`, `permissions.py` (L10) | L3 onward |
| `hook_socket.py` | `friday-hook` listener | L10 |
| `store.py`, `migrations/` | its own SQLite: sessions, nonces, registered proposals, audit | L3, L6 |

Import rule (L3 plan): `friday` never imports `friday_host`; `friday_host` may import only `friday.core.*`, `friday.log`, `friday.storage.db`, `friday.api.websec` and `friday.api.auth`, enforced by a test.

## `tests/` (from L3)

| Path | Responsibility |
|---|---|
| `tests/unit/`, `tests/integration/` | backend unit and integration tests |
| `tests/host/` | companion tests, run without Docker |
| `tests/agent/`, `tests/security/`, `tests/budgets/`, `tests/contract/` | scripted-agent scenarios, security cases, budget tests, local contract checks |
| `tests/fixtures/` | synthetic only: vault, claude-mem, repos, CLI output samples, a fake `vault_git.py`, a fake `claude` |
| `tests/evals/` | `prompts.yaml`, `baseline.json`, `run_evals.py` (L9) |

## `docs/`

| Path | Responsibility | Status |
|---|---|---|
| `docs/architecture/` | this architecture set: the source of truth (owner decision) | this change |
| `docs/architecture/adr/` | one file per ADR, index in `adr/README.md` | this change |
| `docs/specs/` | the approved design (revision 8, now a historical input) and the owner's original scope | built |
| `docs/plans/` | implementation plans per milestone or layer | built |
| `docs/guides/` | documents the build creates: the style guide today; runbooks later | built |
| `docs/handoff/` | onboarding notes for the next session | built |
| `docs/design-references/` | third-party reference images; git-ignored, never committed (D18) | local only |

Conflicts with earlier documents, listed as Proposed changes in [index.md](index.md) and not applied here:

- The design's section 26 puts ADRs in `docs/adr/0001-runtime.md ...`, the design itself in a tool-specific specs folder, the style guide in `docs/style-guide.md` and the runbook in `docs/runbook.md`. The L3 plan (Task 17) creates `docs/adr/0001-...` to `0018-...` and `docs/runbook.md`. This set puts ADRs in `docs/architecture/adr/ADR-NNN-<slug>.md` (P1), and the repo already keeps the style guide in `docs/guides/` (P13).
