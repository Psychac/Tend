# 0003 — Places are assets

Status: accepted (code done; spec amendment awaiting a ruling, see below) · Spec: §6.1, §8.1, §16 ·
Audit: [ARCHITECTURE-AUDIT.md](../ARCHITECTURE-AUDIT.md), "Where I'd simplify further"

## Context

Tend had two models for "a thing that needs attention": `Asset` (a car, a laptop) and `Location`
(a room, an area, a place), in two tables with two repositories, two sets of use cases, and two ways
for an activity to point at one of them (`asset_id` and `location_id`). The spec's own wording is
that Things are "assets, rooms, locations, subscriptions, services and other entities", so the split
was an implementation choice, not a product one. An activity could be tied to a place and an asset
at once, and every list, filter, backup rule and reference check had to handle both.

## Decision

1. **A place is an `Asset`.** `Asset` gains `kind` (`item`, `room`, `area`, `place`) and `parentId`
   (the place it sits in). `Location`, `LocationId`, the `locations` table and its repository are gone.
   `isPlace(kind)` is the one test for "is this a place".
2. **An activity is about exactly one thing**: `Activity.assetId` (a place or an item).
   `Activity.locationId` is gone. Where an activity happens is derived: the thing itself if it is a
   place, otherwise the place it sits in (`locationPath` on the list items).
3. **Only a place can be a parent.** An item cannot sit inside an item (the domain allows the shape;
   the check is in `checkParentPlace`, so it can be relaxed later without a data change).
4. **Item-facing code asks for items.** `repos.assets.list` returns every kind unless `kinds` is
   given; the asset list, alerts, replacement plan and search pass `kinds: ['item']`, so a room never
   gets a "no maintenance recorded" alert. Place code passes the place kinds.
5. **The code keeps the name `Asset`** for the unified thing. Renaming it to `Thing` everywhere is
   mechanical and was left out to keep this change reviewable (see "Still open").
6. **Existing data is converted, not dropped.** `placesToAssets` (`packages/infrastructure/src/places-merge.ts`)
   is one pure function used twice:
   - **Migration 2** on the device: every `locations` row becomes an asset with the same id (so
     every reference stays valid); `assets.location_id` becomes `parent_id`; an activity with a place
     and no asset now points at the place; an activity with both keeps its asset, and the asset is put
     in that place if it had none. The one case that loses information is an activity tied to an
     asset _and_ to a different place than the asset's own, and only that link is dropped.
   - **Backup format 5**: a file of format 4 or earlier is verified against its own checksum, then
     upgraded with the same function, then re-signed. Old backup files keep restoring.
7. **Legacy columns stay for one release** (ADR 0001, step 4). `LEGACY_TABLES` and `LEGACY_COLUMNS`
   in `schema.ts` keep `locations` and the two `location_id` columns in the on-device definition so
   migration 2 can read them. They are never mapped, synced or backed up (the export names its columns
   rather than using `*`).

## Consequences

- One table, one repository, one picker (`ThingSelect`, grouped Places and Assets), one place to put a
  reading or an attachment. Fewer reference rules in backup (`REFERENCES` lost an entry).
- The activity form has one "Applies to" control instead of "Place" and "Asset".
- Filtering activities by place matches the place itself and anything kept in it.
- Sync (Phase 2) has one fewer table and no `locations` stream to define.

## Still open

- **Spec amendment, needs a ruling.** `Tend.md` still lists `Location` (§6.1), a `locations` table
  (§8.1) and a place-or-asset pair on activities. The code now departs from it on purpose. The spec is
  not edited here (it is the authority, and the owner rules on changes to it). Suggested wording is in
  GAPS.md, G-55.
- **Drop the legacy columns and table** in a later release, once no device can still be on data format 1
  (G-56). That is a PowerSync schema change plus a migration 3 that is a no-op.
- **Rename `Asset` to `Thing`** in code, UI routes aside (G-57). Optional.
- Whether an item may sit inside another item (a monitor on a desk). Allowed by the model, refused by
  `checkParentPlace`; decide when a real case appears.
