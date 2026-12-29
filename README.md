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
packages/tend_data/      Local storage: schema, schema step and store, on SQLite (sqlite_async on the phone)
reference-vectors/       Shared JSON test cases for the rules; any implementation must pass them (TX61)
```

The old TypeScript web app was removed from this branch on 30 Nov 2026. It is still on `main`, and in this
branch's history before that date; its spec is in `docs/archive/web-pwa/`.

## Running the Flutter app

Needs Flutter 3.50 or newer.

```bash
cd packages/tend_domain && dart test          # domain tests, no device needed
cd packages/tend_data && dart test            # storage tests, no device needed
cd app && flutter test                        # app tests
sh tool/check.sh                              # every check that must pass before a push (about 2 minutes)
sh tool/install_hooks.sh                      # once per clone, and again when .githooks changes: checks each branch on git push
cd app && flutter run -d web-server --web-port 8080   # then open http://localhost:8080
```

Use `-d web-server` rather than `-d chrome` if your browser policy blocks Flutter's debugging launch.

**Server (from v0.2).** Without an env file the app is solo only, as before. To sign in and sync, copy
`app/env/example.json` to `app/env/dev.json` (or `prod.json`), fill in the Supabase project address and its
anon (publishable) key, and pass it to every run and build:

```bash
cd app && flutter run --dart-define-from-file=env/dev.json
```

Files in `app/env/` other than the example are ignored by git. Never put the service-role (secret) key in
one: the app refuses to start with it (tech spec TX56).
Android-only parts (notifications, file storage, the widget) need the Android SDK and are tracked in
`docs/tend-delivery.md`.
