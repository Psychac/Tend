import type { BackupRow } from '../backup';

type Tables = Readonly<Record<string, readonly BackupRow[]>>;

/**
 * Rewrites the tables of a current backup into the shape backups had before places became
 * assets (format 4 and earlier): a `locations` table, a `location_id` on assets and activities,
 * and no `kind` or `parent_id` on assets. For tests that fake an old backup file.
 */
export function toLegacyShape(
  tables: Tables,
  locations: readonly BackupRow[] = [],
): Record<string, readonly BackupRow[]> {
  return {
    ...tables,
    locations,
    assets: (tables['assets'] ?? []).map((row) => ({
      ...Object.fromEntries(Object.entries(row).filter(([c]) => c !== 'kind' && c !== 'parent_id')),
      location_id: null,
    })),
    activities: (tables['activities'] ?? []).map((row) => ({ ...row, location_id: null })),
  };
}
