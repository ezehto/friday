# Friday

Friday is a single-user personal AI assistant that runs locally. One agent
answers from its user's existing sources (notes, git, later calendar and
email) and shows results as validated widgets on a HUD-style dashboard. Every
sensitive action needs the user's approval.

**Status:** Milestone U, a React dashboard preview on synthetic mock data, is
merged to `main`. There is no backend yet. The next step is Milestone A,
starting with the L3 backend foundation. Milestones and layers (L0 to L22)
are defined in the [architecture set](docs/architecture/mvp-and-future.md) (the [design](docs/specs/2026-11-20-friday-design.md) stops at L21).

## Prerequisites

- Docker with Compose. Everything runs in containers, so Node is not needed on
  the host.
- `make`.
- [pre-commit](https://pre-commit.com/), only if you commit. Its hooks scan
  for secrets (gitleaks, in Docker) and block the private mock overlay.

## Quick start

```sh
git clone https://github.com/ezehto/friday.git
cd friday
make preview
```

Then open http://127.0.0.1:8742.

Before your first commit, turn on the hooks:

```sh
pre-commit install
pre-commit install --hook-type pre-push
```

## Dev loop

The dev container keeps `node_modules` in a named volume that starts empty.
Install dependencies once before anything else:

```sh
docker compose -f compose.dev.yaml run --rm frontend-dev npm ci
```

| Command | What it does |
|---|---|
| `make preview-local` | Starts the Vite dev server at http://127.0.0.1:5740. It polls for file changes, so edits show up on a Windows drive under WSL. |
| `make preview-local-stop` | Stops the dev server. |
| `make check-frontend` | The full gate: overlay guard, compose config checks, then `npm run check` in the container. |

Run a single npm script in the dev container:

```sh
docker compose -f compose.dev.yaml run --rm frontend-dev npm run <script>
```

Scripts in `frontend/package.json`:

- `dev`, `build`
- `lint`, `typecheck`, `test`
- `gen:types`, `gen:check`
- `check:hex`, `check:dashes`
- `check` runs lint, typecheck, `gen:check`, `check:hex`, `check:dashes` and test.

## Repo layout

| Folder | Contents |
|---|---|
| `frontend/` | The React app (Vite, TypeScript), its tests and scripts. |
| `schema/` | JSON Schema for widgets, blocks and envelopes. |
| `scripts/` | Repo scripts. Today: the check that blocks the private mock overlay. |
| `docs/` | Design, plans and guides. |

Inside `frontend/src/`:

| Folder | Contents |
|---|---|
| `blocks/` | Renderers for the closed set of blocks (chart, rows, facts and so on). |
| `widgets/` | The widget panel that holds blocks. |
| `views/` | Pages: board, approvals, traces, sessions, permissions, style guide. |
| `chrome/` | Frame, top bar, background, status and chat line. |
| `mocks/` | Synthetic scenarios and views for the preview. |
| `transport/` | The mock transport and its types. |
| `generated/` | TypeScript types generated from `schema/`. Do not edit by hand. |
| `styles/` | Design tokens and base CSS. |

## Rules for contributors

- The model never writes HTML, CSS or JavaScript. It writes widgets. The page
  draws only the closed set of blocks, and every string is shown as text.
- `schema/` is the contract. `frontend/src/generated/` comes from it. After a
  schema change run `gen:types`. `gen:check` fails when the two differ.
- Colours come from the design tokens. No raw hex values outside the token
  file. `check:hex` enforces it.
- No em dashes or en dashes in UI text or docs. `check:dashes` enforces it.
- This repo is public. Fixtures, mock data, screenshots and docs must be
  synthetic. Nothing personal goes in.
- `frontend/src/mocks/local/` is a private overlay for your own data. It is
  git-ignored and must never be committed. See
  `frontend/src/mocks/local.README.md`. `make preview` never includes it.
- `docs/design-references/` holds third-party reference images. It is
  git-ignored and never committed.

## Dependencies

`npm ci` works with the container's own npm 10.9.4, but `npm install` crashes
on this dependency set. To add or update a dependency, regenerate the lockfile
with the npm version that produced it:

```sh
docker compose -f compose.dev.yaml run --rm frontend-dev npx -y npm@11.21.3 install
```

## Ports

All bound to 127.0.0.1.

| Port | Use |
|---|---|
| 8740 | Backend and dashboard (from L3) |
| 8741 | Host companion confirm page (from L3) |
| 8742 | Dashboard preview |

The dev server uses 5740.

## Docs

- [Design](docs/specs/2026-11-20-friday-design.md): start at "Architecture at a glance".
- [Milestone U plan](docs/plans/2026-11-20-friday-milestone-u-dashboard-preview.md)
- [L3 backend foundation plan](docs/plans/2026-11-20-friday-l3-backend-foundation.md)
- [Style guide](docs/guides/style-guide.md)

## License

MIT. See [LICENSE](LICENSE).
