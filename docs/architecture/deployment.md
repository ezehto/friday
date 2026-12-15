# Deployment

Covers request section 12. Friday is a single-user local app: this PC only, bound to `127.0.0.1` (D3). The MVP and every later release run in containers, split into the `friday` container and the `friday-host` companion on the host (D19, ADR-18). One compose file runs Friday; images are versioned per release; ports are published on `127.0.0.1` only; containers run as a non-root user; no secret is baked into an image. There is no hosted environment, no remote access and no horizontal scaling (non-goals, principle PR10).

## Environments

| Environment | What runs | Status |
|---|---|---|
| Preview | `preview` compose service serving the built SPA on `127.0.0.1:8742` (`make preview`) | built (Milestone U) |
| Frontend dev | `frontend-dev` service in `compose.dev.yaml`, Vite dev server on `127.0.0.1:5740` with file-watch polling (`make preview-local`) | built |
| Local stack | `friday` compose service on `127.0.0.1:8740` plus `friday-host` on the host (`make up`, `make host`) | from L3 |
| Local models | `ollama` service in an optional compose profile, internal network only | from L22, planned |
| Backend dev | `compose.dev.yaml` overlay for `friday`: `FRIDAY_DEV=true`, source bind mount read-only, reload with polling | from L3 |
| CI | GitHub Actions on push and pull request | frontend jobs built; backend jobs from L3 |

## Diagram: deployment

```mermaid
flowchart TB
  subgraph PC["Owner's PC (WSL2, Docker Desktop)"]
    Browser["Browser"]
    subgraph Docker["Docker"]
      Friday["friday container, non-root, read-only root"]
      Preview["preview container, 127.0.0.1:8742"]
      Data[("friday-data volume")]
      Models[("friday-models volume")]
    end
    Host["friday-host process, 127.0.0.1:8741"]
    Sock["host.sock, the only socket mounted in the container"]
    HookSock["hook.sock, 0700 directory, host only"]
    Sources["Vault, career repo, git repos, claude-mem"]
  end
  Browser -->|"127.0.0.1:8740"| Friday
  Browser -->|"127.0.0.1:8741"| Host
  Friday --> Data
  Friday --> Models
  Friday -->|"bind-mounted socket"| Sock
  Host --> Sock
  Host --> HookSock
  Host --> Sources
  Friday -->|"read-only mounts"| Sources
```

## The `friday` container

| Aspect | Rule |
|---|---|
| Image | multi-stage `Dockerfile`: `spa-build` (Node) builds the SPA; the runtime stage is `python:3.12-slim-bookworm` pinned by digest, with uv, the backend and the Claude Code CLI version pinned. See the Node conflict below. |
| User | the owner's uid and gid (`FRIDAY_UID`, `FRIDAY_GID`), so the companion socket keeps mode 0600 |
| Filesystem | read-only root; tmpfs `/tmp` and `/run/friday`; `cap_drop: [ALL]`; `no-new-privileges`; no Docker socket; no host network |
| Ports | backend binds `0.0.0.0:8740` inside; compose publishes `127.0.0.1:8740:8740`; a compose lint fails any published port without `127.0.0.1:` |
| Volumes | `friday-data` at `/data` (SQLite under `/data/db`, the lean CLI config `/data/claude`, the SDK cwd `/data/sdk-cwd`, CLI home); `friday-models` at `/models` |
| Read-only bind mounts | the vault at `/vault`; the career-roadmap repo at `/career`; the owner's Claude Code credentials file into `/data/claude` (D25) |
| Socket mount | the companion channel socket at `/run/friday-host/host.sock` (A25) |
| Secrets | compose secret `host_key` at `/run/secrets/host_key` |
| Startup checks | `/data` must be a named-volume mount, not 9p or drvfs; migrations; login probe; SDK startup check; companion health |
| Healthcheck | `GET /health` |

Node in the runtime image (conflict, not resolved here): the design (sections 25 and 26) plans a Node 22 runtime in the runtime stage for the Claude Code CLI. The L3 plan's recorded owner answer (Q1) says no Node in the runtime image: install the pinned native Claude Code binary, checksum-verified, and point the SDK's `cli_path` at it; Node stays in `spa-build`. Listed as P3 in [index.md](index.md).

## The `friday-host` companion

- A host process running as the owner, started with `make host` (`uv run friday-host serve`). It runs on the host because it must reach the owner's real Claude Code sessions, his terminal and host files (ADR-18).
- Binds its confirm page to `127.0.0.1:8741` only and refuses any other host. A second instance exits with a clear message and never unlinks the live socket (L3 plan).
- Host locations (defaults from the design and the L3 plan, under the owner's home directory): a config directory (`~/.config/friday/`, 0700) holding `repos.toml`, `host.secret`, `hook.secret` and `secrets/` for compose secrets; a state directory (`~/.local/state/friday/`, 0700) holding `host.sock`, `hook.sock` and `host.sqlite3`; the helper at `~/.local/share/friday/bin/friday-hook`. If A25 shows only a directory mount survives a companion restart, the L3 owner answer (Q3) moves `host.sock` into a dedicated `channel/` subdirectory (P5).
- Python venv on the Linux filesystem (`UV_PROJECT_ENVIRONMENT` under the owner's cache directory), never on the Windows drive.

## The `ollama` service (L22, optional profile, planned)

For local models (ADR-027, P29). It exists only in a compose profile (for example `local-models`); without the profile nothing starts, and `friday` has no `depends_on` for it, so Claude-only use never needs it. The settings below were exercised in spike A30; the full record is in the [A30 results](../guides/spike-a30-local-model-results.md).

| Aspect | Rule |
|---|---|
| Image | pinned by digest; the digest and the model digest go in the runbook, and an upgrade reruns the contract tests and the local eval. A30 ran Ollama 0.40.22 with `qwen3.5:4b-q4_K_M` |
| User and filesystem | non-root (D19): A30 ran it as uid 10001 with a read-only root, `cap_drop: [ALL]` and `no-new-privileges`. Writable: the models volume and a home directory for the generated key. A tmpfs `/tmp` was mounted; running without it is untested |
| Network | internal network shared with `friday`, no internet route while serving, no `ports` entry; `compose_lint` fails a published port |
| GPU | a GPU reservation in compose. Passthrough worked in A30 |
| Models | a named volume, pulled by an explicit make target (name set in L22) in a one-off container that has internet access; Friday never pulls a model by itself |
| Settings | `OLLAMA_NO_CLOUD=1`, `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_MAX_LOADED_MODELS=1`, `OLLAMA_MAX_QUEUE=8`, an 8 GB memory limit, `num_ctx` 16,384 for every role, `keep_alive` 5 minutes (the default) |
| Start | Friday preloads the model when the local-models stack starts (an A30 condition: the first load after a server start took 44.0 s, over the 30 s limit). L22 retests that first load; suspected causes are Docker Desktop disk reads and the memory limit. The L22 plan must name what triggers the preload, choose `keep_alive` deliberately (the default of 5 minutes unloads the model again), and test the first real tool request after a server start and after a long idle gap. A first load still over 30 s goes back to the owner |
| Acceptance | `ollama ps` shows 100% GPU; requests to Ollama carry no credential |

## Lean agent login (D25, D27, A29)

The lean agent uses the owner's existing Claude Code subscription login by mounting only his credentials file, read-only, into the container's own config directory. It is never mounted read-write and no writable copy is made. The A29 spike runs first in L3: pass means lean calls work for a full day across a host-side refresh with the host login untouched. If refresh needs write access, the lean agent runs through the companion with the host login (D27); then `claude setup-token` (declined for now). The L3 plan's owner answer (Q2) applies the same fallback when the container does not see a host-side refresh (P4).

## Database

SQLite on the `friday-data` volume (ADR-3), WAL mode, numbered migrations applied at startup, idempotent. Reset is a deliberate data-loss step (`make down` then remove the volume), documented in the runbook. The companion has its own SQLite in its state directory.

## Secrets and configuration

Configuration is environment variables with the `FRIDAY_` prefix ([system.md](system.md)), set in `compose.yaml` and `compose.dev.yaml`. Secrets are compose secrets (files 0600 on the host under the companion's config directory) and companion-only 0600 files. Details in [security.md](security.md).

## CI and CD

CI exists today for the frontend; backend jobs arrive in L3. There is no CD: the owner deploys locally with `make image` and `make up`. Pushing to the remote and the GitHub workflow runs are the owner's steps.

| Job | What | Status |
|---|---|---|
| `frontend` | overlay guard over the index and history, `npm ci`, `npm run check` (lint, typecheck, generated-type freshness, hex and dash checks, tests) | built |
| `secrets` | gitleaks over the git history | built |
| `image` | `docker build --target preview` | built |
| `e2e` | compose up the preview, Playwright CLI smoke test | built |
| `backend-lint-types` | ruff, mypy strict, unit tests | L3 |
| `companion-tests` | `tests/host` on the runner without Docker | L3 |
| `backend-image` | backend tests inside the built test image; runtime image build and image-history secret scan | L3 |
| `compose-lint` | published ports start with `127.0.0.1:`; `friday` service hardening | L3 |
| end-to-end against the backend | compose up and Playwright CLI headless | L8 |

Contract checks against real tools (`make contract`) and the live eval set never run in CI (D8).

## Monitoring

Local only: health endpoints, the Modules view (adapter and companion health), board alerts and the tray, the Traces view and `friday trace` / `friday report` ([observabilitThe design does not specify backup or restore. Proposed in ADR-019: `make backup` (a one-off container using SQLite's online backup, not the read-only CLI) and `friday-host backup` write to a 0700 folder on the Linux filesystem outside the repo; the backend also writes a pre-migration copy to `/data/backups/` (at most 3, same volume, so no protection against volume loss). Backups honour D17: deleted after 7 days and on every purge. Restore takes both databases from the same point, expires every non-terminal proposal on both sides and appends a `restored_from` audit row. Nothing in the vault, claude-mem or git needs Friday backups, because Friday is not their source of truth. Release versioning and rollback: ADR-023 (Proposed). Log rotation: ADR-024 (Proposed).elease versioning and rollback: ADR-023 (Proposed). Log rotation: ADR-024 (Proposed).

## Makefile targets

| Target | What | Status |
|---|---|---|
| `preview`, `preview-local`, `preview-local-stop`, `check-frontend`, `check-dist-overlay` | preview and frontend gate | built |
| `lint`, `types`, `unit` | backend checks on the host | L3 |
| `check` | lint, types, unit tests, secret scan, compose lint, image scan (`image-scan`, which builds the image first) | L3 |
| `test`, `image`, `image-test`, `image-scan`, `compose-lint`, `up`, `down`, `dev`, `logs`, `login`, `host` | backend build, run and checks | L3 |
| `contract` | local-only contract and bridge contract checks | L5 |
| model pull | explicit pull of the local model into its volume (name set in L22) | L22 |
| `samples` | server-generated widget samples | L8 |
| `eval` | live eval set | L9 |

## Platform notes

- WSL2 on a Windows drive: the repo sits on a drvfs mount, which is slow for many small files, so `node_modules`, virtualenvs and databases live on the Linux filesystem or a named volume. File watching needs polling.
- Docker 28.3.2 (Docker Desktop) and Compose v2.39.1 were verified on 2026-11-20. Unix-socket bind mounts and host-loopback reach under Docker Desktop are unverified until A25.
- Ports avoided because other local software uses them: 8000, 8001, 5432, 5433, 6379, 6380, 37700, 5173.
