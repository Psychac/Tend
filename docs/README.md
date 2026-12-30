# Tend docs

Tend is a phone-first Flutter app that remembers everything recurring in your life, with optional social items. These are the current documents. Start here.

| File                                       | Question it answers                                                                                                                                    |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [tend-product.md](tend-product.md)         | What are we building and why? Vision, goals, scope, principles, decisions log, open questions                                                          |
| [tend-domain-spec.md](tend-domain-spec.md) | How does tracking behave? The model, rules, evaluation, social, settings. **The authority on behaviour**                                               |
| [tend-tech-spec.md](tend-tech-spec.md)     | How is it built? Stack, repo, storage, sync, notifications, backend, testing                                                                           |
| [tend-ux-spec.md](tend-ux-spec.md)         | What do screens look and feel like? Navigation, screens, copy, plain words, the visual identity (colours, type, spacing)                                |
| [design/](design/README.md)                | The screen designs: one clickable file per screen, in the redesign look. How to view, change and build from them                                      |
| [tend-delivery.md](tend-delivery.md)       | What ships when, and where are we? Stages, gates, not-in-v1, risks, status. Update it when something moves                                             |
| [tend-variations.md](tend-variations.md)   | Agreed design, not built yet: items whose amount, name or time differs by weekday or in turn. Moves into the specs as it is built |
| [tend-dark-mode.md](tend-dark-mode.md) | Agreed design, being built: dark mode, its colours and the steps |
| [tend-phone-checklist.md](tend-phone-checklist.md) | What must be tried on two phones before 0.3.0 is released?                                                                                     |
| [tend-build-log.md](tend-build-log.md)     | How was each stage built? Decisions along the way, step tables, measurements, what the phones taught us. A record                                      |
| [tend-fix-list.md](tend-fix-list.md)       | What is broken or missing in what is built? Open bugs, gaps and code-quality items, with fixes and status                                                |
| [reference/](reference/)                   | Inputs that rarely change: the [competitor research](reference/habit-apps-research.md) and the general [design standard](reference/design-standard.md) |

## Which one wins

If two current docs disagree, fix the doc; do not guess.

1. **Behaviour:** the domain spec.
2. **Implementation:** the tech spec.
3. **Screens and copy:** the UX spec, with the design files in `design/` showing it. If the two differ, fix one of them before building.
4. **Scope and priority:** the product doc.
5. **What ships in a stage:** the delivery doc.

Anything in `reference/` informs but does not decide.

## Keeping this tidy

- One topic lives in one doc; other docs link to it instead of repeating it.
- Rules in the domain spec have stable IDs (for example `[E3]`); cite them rather than restating.
- When something moves, update [tend-delivery.md](tend-delivery.md). When a doc is replaced, delete it; git history keeps it. Finished work and history go to [tend-build-log.md](tend-build-log.md), not the live docs.
