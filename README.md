# Tend

Tend remembers everything recurring in your life (chores, maintenance, life admin and habits), so you
don't have to. You tell it once, it works out what is due, and marking something done takes one tap.
Later, you can share an item or keep a habit going together with a friend.

**Current direction (17 Nov 2026):** a phone-first **Flutter** app, Android first. It is being built in
three stages: v0.1 Solo (offline, no account), v0.2 Together, v0.3 Shared.

## Documents

Start at [docs/README.md](docs/README.md).

| File                                                    | What it is                                                   |
| ------------------------------------------------------- | ------------------------------------------------------------ |
| [docs/tend-product.md](docs/tend-product.md)            | Vision, scope, principles, decisions, open questions         |
| [docs/tend-domain-spec.md](docs/tend-domain-spec.md)    | The domain model. The authority for behaviour                |
| [docs/tend-tech-spec.md](docs/tend-tech-spec.md)        | Stack, storage, sync, notifications, testing                 |
| [docs/tend-ux-spec.md](docs/tend-ux-spec.md)            | Screens, copy, plain words                                   |
| [docs/tend-delivery.md](docs/tend-delivery.md)          | Stages, gates, risks and what is done and pending            |
| [docs/archive/web-pwa/](docs/archive/web-pwa/README.md) | The old web app's spec, audits and decisions. **Superseded** |

## Where things are

```
app/                     The Flutter app (Today, Everything, You, add and edit)
packages/tend_domain/    Pure-Dart domain: schedules, windows, outcomes, streaks, presets, export
```

Everything else (`apps/web`, `packages/domain`, `application`, `contracts`, `infrastructure`, `tests/e2e`)
is the old TypeScript web app. It is kept as the behaviour reference for the Dart port and is not part of v1.

## Running the Flutter app

Needs Flutter 3.50 or newer.

```bash
cd packages/tend_domain && dart test          # domain tests, no device needed
cd app && flutter test                        # app tests
cd app && flutter run -d web-server --web-port 8080   # then open http://localhost:8080
```

Use `-d web-server` rather than `-d chrome` if your browser policy blocks Flutter's debugging launch.
Android-only parts (notifications, PowerSync storage, the widget) need the Android SDK and are tracked in
`docs/tend-delivery.md`.

---

# Legacy: the old web app (superseded)

> Everything below describes the previous offline-only PWA, which is **not** the current plan. It still
> builds and runs from `main`, and its spec now lives in `docs/archive/web-pwa/`.

The old Tend kept track of the upkeep that homes, vehicles, belongings and digital life need, as an
installable web app that works offline. It was fully offline, with no accounts or server.

## Requirements

- Node.js 22 or newer
- pnpm 12 (the version is pinned by `packageManager` in `package.json`; `corepack enable` will
  pick it up)

## Getting started

```bash
pnpm install
pnpm dev          # http://localhost:5173
```

Open the app, add an activity (or pick a starter), and reload: it is still there, because it
lives in your browser.

## What it does

- Activities with flexible schedules: calendar, fixed interval, after completion, by usage, after
  another activity, or when a reading crosses a limit.
- Dashboard, calendar and routines views of what is due, with snooze and move.
- Log what was done, with cost, notes, readings and attachments; correct it later.
- Assets (home, vehicles, belongings, digital) with measurement history.
- Search across activities, assets and notes.
- History and insights, with a CSV export of History.
- Reminders, a backup reminder, and backup and restore from Settings.
- A change log of recent edits in Settings.

## Everyday commands

Run these from the repository root.

| Command          | What it does                                                        |
| ---------------- | ------------------------------------------------------------------- |
| `pnpm dev`       | Start the app with hot reload                                       |
| `pnpm test`      | Unit and component tests in every package (Vitest)                  |
| `pnpm typecheck` | TypeScript checks in every package                                  |
| `pnpm lint`      | ESLint                                                              |
| `pnpm format`    | Format everything with Prettier (`pnpm format:check` only checks)   |
| `pnpm build`     | Type-check and build every package; the app goes to `apps/web/dist` |
| `pnpm hooks`     | Install the pre-push check (once per clone)                         |

Before sending a change, run `pnpm lint`, `pnpm typecheck` and `pnpm test`. `pnpm hooks` installs a
pre-push hook that runs them (plus `format:check`) for you; skip it once with `git push --no-verify`.

### End-to-end tests

The Playwright suite in `tests/e2e` drives a real browser against a production build
(`vite preview` on port 4173).

```bash
pnpm --filter @tend/e2e exec playwright install chromium-headless-shell   # once
pnpm test:e2e
```

Set `PW_CHANNEL` (for example `chrome` or `msedge`) to use a browser you already have installed.
The suite covers things unit tests cannot, such as working offline, two tabs open at once,
backup and restore, reminders and attachments.

## How the code is organised

A pnpm workspace with four packages, one app and an end-to-end test package. Dependencies point
inward: the domain knows nothing about the rest.

```
apps/web                  React app: screens, routing, layout, browser adapters
packages/application      Use cases: create, complete, schedule, back up, alerts, presets
packages/domain           Entities, scheduling rules and invariants. Pure TypeScript
packages/contracts        Interfaces the application needs: repositories, unit of work, storage
packages/infrastructure   Platform-neutral adapters: SQL repositories, schema, backup, migrations
tests/e2e                 Playwright tests that drive the built app in a real browser
```

- **domain** has no dependencies. It holds the entities (activity, schedule, occurrence,
  completion, asset, measurement) and the scheduling strategies: calendar, fixed interval,
  after completion, by usage, after another activity, and when a reading crosses a limit.
- **application** holds one function per thing a person can do. Each runs in a single
  transaction, so it applies fully or not at all. Screens call these, never the database.
- **contracts** are the interfaces between them, so the database could be swapped without
  touching a use case.
- **infrastructure** implements the contracts on top of a small SQL interface, and owns the
  table schema, versioned local migrations and the backup format. It has no browser or PowerSync
  code, so it runs in Node tests and could serve another client.
- **apps/web** is the presentation layer. `features/` has one folder per area (activities,
  assets, attachments, dashboard, household, digital-upkeep, routines, history, insights,
  calendar, search, reminders, diagnostics, settings). `infrastructure/` holds the adapters that need the browser:
  `powersync/` (the on-device database), `attachments/` (file storage) and `notifications/`
  (browser notifications and the reminder engine). `shared/` is split into `ui/`, `hooks/` and
  `utilities/`.

Unit and component tests sit next to the code. Test helpers that build an in-memory database
live in each package's `testing/` folder. End-to-end tests are in `tests/e2e`.

## Things worth knowing

- **Data lives in the browser.** Clearing site data or losing the device loses it. Settings has
  backup and restore (JSON, or a zip with attached files). Backups and local data are **not
  encrypted** ([ADR 0002](docs/archive/web-pwa/decisions/0002-local-data-protection.md)).
- **Reminders are computed on demand**, when the app is open or comes back into view. Nothing
  runs in the background before Web Push exists (ADR-019).
- **Local schema changes** are additive where possible. Anything that needs code goes in
  `packages/infrastructure/src/migrations.ts`
  ([ADR 0001](docs/archive/web-pwa/decisions/0001-local-schema-migrations.md)). Backups carry their own format
  version.
- **No secrets in the app.** It tells people not to store passwords, authentication secrets or
  recovery codes, and the client holds no server credentials.
- **Changes are audited locally.** Settings shows recent changes (edits, snoozes, moves,
  readings) from a change log kept on the device.
- **Errors stay on the device.** Settings → Diagnostics shows recent errors and a report you can
  copy. Nothing is sent anywhere.

## Deploying

Tend is a static site. [deployment/vercel/README.md](deployment/vercel/README.md) covers the
Vercel setup. There is no continuous
integration, and none is planned (G-06 in the archived gap list is deferred), so run `pnpm lint`,
`pnpm typecheck` and `pnpm test` before a change goes out.
