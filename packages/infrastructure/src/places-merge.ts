import type { SqlValue } from './sql';

/**
 * Locations became Assets. Until then a place lived in its own `locations` table, an asset or an
 * activity pointed at it with `location_id`, and an activity could be tied to a place and an
 * asset at once. Now a place is an asset whose `kind` is not `item`, a thing sits in a place
 * through `parent_id`, and an activity is about exactly one thing (`asset_id`).
 *
 * This one pure function converts rows of the old shape to the new. It serves both the on-device
 * migration (migrations.ts) and the upgrade of a backup file made before the change
 * (backup.ts), so the two cannot disagree. Place ids are kept, so every reference to a place
 * stays valid.
 */
export type Row = Readonly<Record<string, SqlValue>>;

export interface OldShape {
  readonly locations: readonly Row[];
  readonly assets: readonly Row[];
  readonly activities: readonly Row[];
}

export interface NewShape {
  /** Existing assets (as items, placed where they were) followed by one asset per old place. */
  readonly assets: readonly Row[];
  readonly activities: readonly Row[];
  /** Activities that had both a place and an asset, and whose asset already sat somewhere else. */
  readonly droppedPlaceLinks: number;
}

/** Every column of an asset row, so a place can be written as one. */
export interface PlaceDefaults {
  readonly assetColumns: readonly string[];
}

const text = (v: SqlValue | undefined): string | null =>
  typeof v === 'string' && v !== '' ? v : null;

export function placesToAssets(old: OldShape, defaults: PlaceDefaults): NewShape {
  const assets = new Map<string, Record<string, SqlValue>>();

  for (const row of old.assets) {
    const { location_id, ...rest } = row;
    assets.set(String(row['id']), {
      ...rest,
      // Already converted rows (a second run) keep what they have.
      kind: text(row['kind']) ?? 'item',
      parent_id: text(row['parent_id']) ?? text(location_id),
    });
  }

  for (const place of old.locations) {
    const blank = Object.fromEntries(defaults.assetColumns.map((c) => [c, null]));
    assets.set(String(place['id']), {
      ...blank,
      id: place['id'] ?? null,
      owner_id: place['owner_id'] ?? null,
      created_at: place['created_at'] ?? null,
      updated_at: place['updated_at'] ?? null,
      version: place['version'] ?? 1,
      name: place['name'] ?? null,
      kind: text(place['kind']) ?? 'place',
      parent_id: text(place['parent_id']),
      status: 'active',
    });
  }

  let dropped = 0;
  const activities = old.activities.map((row): Row => {
    const { location_id, ...rest } = row;
    const place = text(location_id);
    if (place === null) return rest;
    const assetId = text(row['asset_id']);
    if (assetId === null) return { ...rest, asset_id: place };
    // Both a place and an asset: keep the asset, and put it in that place if it has none yet.
    const thing = assets.get(assetId);
    if (thing && text(thing['parent_id']) === null) thing['parent_id'] = place;
    else if (!thing || text(thing['parent_id']) !== place) dropped += 1;
    return rest;
  });

  return { assets: [...assets.values()], activities, droppedPlaceLinks: dropped };
}
