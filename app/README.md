# Tend app

The Flutter app. Behaviour lives in [`packages/tend_domain`](../packages/tend_domain), storage and sync in [`packages/tend_data`](../packages/tend_data); this package is the screens and the glue. The docs start at [`docs/README.md`](../docs/README.md).

## Where things live

| Folder            | What is in it                                                                                                                                                                                                                       |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lib/main.dart`   | Start-up: opens storage, wires the controller, sync and reminders, runs the app                                                                                                                                                     |
| `lib/state/`      | App state with no Flutter widgets: `TendController` and the parts it owns (`reads`, `view_cache`, `write_queue`, `day_clock`), the Add screen's `ItemDraft`, and reminder planning glue                                             |
| `lib/data/`       | Where the controller's data is kept: the `TendStore` interface and its SQLite implementation                                                                                                                                        |
| `lib/platform/`   | Phone and OS services: notifications, the home-screen widget, the background top-up, files, time zones, device settings, build config                                                                                               |
| `lib/words/`      | Everything the app says built from domain values, in English: dates, schedules, times of day (12- or 24-hour), status lines, reminder lines. The domain returns values only (QS12); another language is another copy of this folder |
| `lib/sync/`       | Accounts, push and the sync schedule (tech spec section 9)                                                                                                                                                                          |
| `lib/social/`     | People and sharing: the social model, its server and a fake for tests                                                                                                                                                               |
| `lib/ui/kit/`     | The design system: `tokens` (every colour, size and duration, TX67), `theme`, `primitives` (buttons, pressables) and `kit` (cards, chips, rows built from them)                                                                     |
| `lib/ui/screens/` | One file per screen or sheet; `people/` holds the People tab and its screens                                                                                                                                                        |
| `lib/ui/`         | What ties the screens together: `shell` (the tabs), `scope` (how a screen reaches the controller) and `feedback` (Undo and the one-tap actions)                                                                                     |
| `lib/bench/`      | The on-device benchmark (`flutter build apk --release -t lib/bench/bench_main.dart`)                                                                                                                                                |

A rule of thumb: `words/` imports only the domain; `state/` and `data/` never import `ui/`, and a screen reaches data only through the controller.
