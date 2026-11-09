import { exportBackup } from './backup';
import { createNodeSqliteDatabase } from './testing/node-sqlite';
import { DatabaseTooNewError, migrateLocalDatabase, type Migration } from './migrations';
import type { SqlDatabase } from './sql';

const OWNER = '00000000-0000-4000-8000-000000000001';

/** A database as an older version of the app left it: data present, no version recorded. */
async function seededV1(): Promise<SqlDatabase> {
  const db = createNodeSqliteDatabase();
  const now = '2026-01-01T00:00:00.000Z';
  await db.execute(
    `INSERT INTO categories (id, owner_id, created_at, updated_at, version, name) VALUES (?, ?, ?, ?, 1, ?)`,
    ['c1', OWNER, now, now, 'Home'],
  );
  await db.execute(
    `INSERT INTO activities (id, owner_id, created_at, updated_at, version, name, type, priority, category_id)
     VALUES (?, ?, ?, ?, 1, ?, 'routine', 'medium', 'c1')`,
    ['a1', OWNER, now, now, 'Water plants'],
  );
  return db;
}

const versionOf = async (db: SqlDatabase) =>
  (
    await db.getAll<{ value: string }>("SELECT value FROM local_meta WHERE id = 'schema_version'")
  )[0]?.value;

const addPriorityNote: Migration = {
  version: 2,
  description: 'Backfill: tag existing activities',
  run: async (tx) => {
    await tx.execute("UPDATE activities SET description = 'migrated' WHERE description IS NULL");
  },
};

describe('local schema migrations', () => {
  it('leaves an existing database with no places alone, and records the version', async () => {
    const db = await seededV1();
    expect(await migrateLocalDatabase(db)).toEqual({ from: 1, to: 2 });
    expect(await versionOf(db)).toBe('2');
    expect(await db.getAll('SELECT id FROM activities')).toHaveLength(1);
    expect(await migrateLocalDatabase(db)).toEqual({ from: 2, to: 2 });
  });

  it('moves places into assets: same ids, items placed where they were, one thing per activity', async () => {
    const db = await seededV1();
    const t = '2026-01-01T00:00:00.000Z';
    const place = (id: string, name: string, kind: string, parent: string | null) =>
      db.execute(
        `INSERT INTO locations (id, owner_id, created_at, updated_at, version, name, kind, parent_id)
         VALUES (?, ?, ?, ?, 3, ?, ?, ?)`,
        [id, OWNER, t, t, name, kind, parent],
      );
    await place('l-house', 'House', 'place', null);
    await place('l-kitchen', 'Kitchen', 'room', 'l-house');
    await place('l-garage', 'Garage', 'room', 'l-house');
    // An old asset in the kitchen, and one with no place.
    const asset = (id: string, name: string, loc: string | null) =>
      db.execute(
        `INSERT INTO assets (id, owner_id, created_at, updated_at, version, name, status, location_id)
         VALUES (?, ?, ?, ?, 2, ?, 'active', ?)`,
        [id, OWNER, t, t, name, loc],
      );
    await asset('as-fridge', 'Fridge', 'l-kitchen');
    await asset('as-car', 'Car', null);
    // Activities: place only; place and an asset that has no place; place and an asset elsewhere.
    const activity = (id: string, asset: string | null, loc: string | null) =>
      db.execute(
        `INSERT INTO activities (id, owner_id, created_at, updated_at, version, name, type, priority, asset_id, location_id)
         VALUES (?, ?, ?, ?, 1, ?, 'routine', 'normal', ?, ?)`,
        [id, OWNER, t, t, id, asset, loc],
      );
    await activity('ac-place-only', null, 'l-kitchen');
    await activity('ac-car-in-garage', 'as-car', 'l-garage');
    await activity('ac-fridge-in-garage', 'as-fridge', 'l-garage');

    expect(await migrateLocalDatabase(db)).toEqual({ from: 1, to: 2 });

    const things = await db.getAll<{
      id: string;
      kind: string;
      parent_id: string | null;
      status: string;
      name: string;
    }>('SELECT id, kind, parent_id, status, name FROM assets ORDER BY id');
    const byId = Object.fromEntries(things.map((x) => [x.id, x]));
    expect(byId['l-house']).toMatchObject({
      kind: 'place',
      parent_id: null,
      status: 'active',
      name: 'House',
    });
    expect(byId['l-kitchen']).toMatchObject({ kind: 'room', parent_id: 'l-house' });
    expect(byId['as-fridge']).toMatchObject({ kind: 'item', parent_id: 'l-kitchen' });
    // The car had no place, so the activity's place became the car's place.
    expect(byId['as-car']).toMatchObject({ kind: 'item', parent_id: 'l-garage' });

    const acts = Object.fromEntries(
      (
        await db.getAll<{ id: string; asset_id: string | null; location_id: string | null }>(
          'SELECT id, asset_id, location_id FROM activities',
        )
      ).map((x) => [x.id, x]),
    );
    expect(acts['ac-place-only']).toMatchObject({ asset_id: 'l-kitchen', location_id: null });
    expect(acts['ac-car-in-garage']).toMatchObject({ asset_id: 'as-car', location_id: null });
    // The fridge already sat in the kitchen, so the garage link is the one thing lost.
    expect(acts['ac-fridge-in-garage']).toMatchObject({ asset_id: 'as-fridge', location_id: null });
    expect(await db.getAll('SELECT id FROM locations')).toHaveLength(0);
  });

  it('shows the converted data through a backup that carries no locations', async () => {
    const db = await seededV1();
    await db.execute(
      `INSERT INTO locations (id, owner_id, created_at, updated_at, version, name, kind) VALUES ('l1', ?, 't', 't', 1, 'Shed', 'room')`,
      [OWNER],
    );
    await migrateLocalDatabase(db);
    const backup = await exportBackup(db, '2026-11-08T00:00:00.000Z');
    expect(backup.tables.assets.map((a) => [a['id'], a['kind']])).toEqual([['l1', 'room']]);
    expect(Object.keys(backup.tables)).not.toContain('locations');
  });

  it('upgrades a v1 database to v2 with its data intact', async () => {
    const db = await seededV1();
    expect(await migrateLocalDatabase(db, [addPriorityNote])).toEqual({ from: 1, to: 2 });
    expect(await versionOf(db)).toBe('2');
    const [a] = await db.getAll<{ name: string; description: string; category_id: string }>(
      'SELECT name, description, category_id FROM activities',
    );
    expect(a).toEqual({ name: 'Water plants', description: 'migrated', category_id: 'c1' });
    expect(await db.getAll('SELECT id FROM categories')).toHaveLength(1);
  });

  it('is safe to run again and on an empty database', async () => {
    const db = createNodeSqliteDatabase();
    expect(await migrateLocalDatabase(db, [addPriorityNote])).toEqual({ from: 1, to: 2 });
    expect(await migrateLocalDatabase(db, [addPriorityNote])).toEqual({ from: 2, to: 2 });
  });

  it('runs several migrations in order', async () => {
    const db = await seededV1();
    const order: number[] = [];
    const m = (version: number): Migration => ({
      version,
      description: `v${version}`,
      run: async () => void order.push(version),
    });
    expect(await migrateLocalDatabase(db, [m(3), m(2), m(4)])).toEqual({ from: 1, to: 4 });
    expect(order).toEqual([2, 3, 4]);
  });

  it('rolls a failed migration back and keeps the last good version', async () => {
    const db = await seededV1();
    const broken: Migration = {
      version: 3,
      description: 'fails halfway',
      run: async (tx) => {
        await tx.execute("UPDATE activities SET name = 'half done'");
        throw new Error('boom');
      },
    };
    await expect(migrateLocalDatabase(db, [addPriorityNote, broken])).rejects.toThrow('boom');
    expect(await versionOf(db)).toBe('2');
    const [a] = await db.getAll<{ name: string }>('SELECT name FROM activities');
    expect(a?.name).toBe('Water plants');
  });

  it('refuses data from a newer app and changes nothing', async () => {
    const db = await seededV1();
    await db.execute("INSERT INTO local_meta (id, value) VALUES ('schema_version', '9')");
    await expect(migrateLocalDatabase(db, [addPriorityNote])).rejects.toBeInstanceOf(
      DatabaseTooNewError,
    );
    expect(await versionOf(db)).toBe('9');
    expect(await db.getAll('SELECT id FROM activities')).toHaveLength(1);
  });

  it('rejects a migration list with gaps', async () => {
    await expect(
      migrateLocalDatabase(createNodeSqliteDatabase(), [{ ...addPriorityNote, version: 3 }]),
    ).rejects.toThrow(/without gaps/);
  });

  it('keeps the version row out of backups', async () => {
    const db = await seededV1();
    await migrateLocalDatabase(db, [addPriorityNote]);
    const backup = await exportBackup(db, '2026-02-01T00:00:00.000Z' as never);
    expect(Object.keys(backup.tables)).not.toContain('local_meta');
    expect(backup.counts.activities).toBe(1);
  });
});
