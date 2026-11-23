# Archive: the web PWA era (superseded)

**Everything in this folder describes the old Tend: an offline-only web app (PWA) in TypeScript, centred on
assets, lifecycle and an activity inventory. It is no longer the plan. Do not build from it, and do not treat
it as the spec.**

The current direction (17 Nov 2026) is a phone-first Flutter app with habits and social items. Read these
instead:

- [`../../tend-product.md`](../../tend-product.md): vision, scope, principles, decisions
- [`../../tend-domain-spec.md`](../../tend-domain-spec.md), [`../../tend-tech-spec.md`](../../tend-tech-spec.md) and [`../../tend-ux-spec.md`](../../tend-ux-spec.md): behaviour, build and screens for v1
- [`../../tend-delivery.md`](../../tend-delivery.md): stages, gates and what is done and pending

## What is here and what it is still good for

| File                                                          | Status                                                      | Still useful for                                                                                                                                  |
| ------------------------------------------------------------- | ----------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Tend.md`                                                     | Superseded spec (v0.6, 5 Nov 2026)                          | Behaviour reference for scheduling strategies, grace, pause, skip and corrections. Where it disagrees with the current docs, the current docs win |
| `GAPS.md`, `BACKLOG.md`                                       | Closed. They track the old web app against the old spec     | History only. None of the open items carry over                                                                                                   |
| `ARCHITECTURE-AUDIT.md`, `UX-AUDIT.md`                        | Findings about the old web app                              | UX lessons worth re-checking in the new app                                                                                                       |
| `SPIKE-derived-due.md`, `decisions/0004-derived-due-dates.md` | The derived-due idea                                        | Adopted into the new model: occurrences are derived, never stored                                                                                 |
| `decisions/0001`, `0002`                                      | Local schema migrations and data protection for the web app | Not applicable to the Flutter app                                                                                                                 |
| `decisions/0003-places-are-assets.md`                         | Asset inventory                                             | Parked; assets are out of scope for v1                                                                                                            |
| `DESIGN.md`                                                   | Visual and interaction spec for the web UI                  | Ideas for polish. The new rules (one primary action per screen, three or fewer choices, calm and no guilt) are in `tend-ux-spec.md`               |

## What else is old

The TypeScript packages (`packages/domain`, `application`, `contracts`, `infrastructure`), `apps/web` and
`tests/` are the old implementation. They stay in the repo as the behaviour reference for the Dart port in
`packages/tend_domain`, and are not part of v1.

The files here are not edited any more. Links between them still work because they moved together.
