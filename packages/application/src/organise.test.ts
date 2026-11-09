import type { Result } from '@tend/domain';
import {
  archiveActivity,
  createActivity,
  createAsset,
  createCategory,
  createPlace,
  deleteCategory,
  deletePlace,
  listActivities,
  listAssets,
  listCategories,
  listPlaces,
  updateActivity,
  updateAsset,
  updateCategory,
  updatePlace,
} from './index';
import { createHarness } from './testing/harness';

const must = <T>(r: Result<T>): T => {
  if (!r.ok) throw new Error(`${r.error.code}: ${r.error.message}`);
  return r.value;
};

describe('categories', () => {
  it('creates, renames and lists categories with how often they are used', async () => {
    const h = createHarness();
    const cleaning = must(
      await createCategory(h.deps, { name: ' Cleaning ', description: 'Regular upkeep' }),
    );
    expect(cleaning.name).toBe('Cleaning');
    must(await createActivity(h.deps, { name: 'Mop', type: 'cleaning', categoryId: cleaning.id }));
    must(await createAsset(h.deps, { name: 'Vacuum', categoryId: cleaning.id }));

    const renamed = must(
      await updateCategory(h.deps, { categoryId: cleaning.id, name: 'Home cleaning' }),
    );
    expect(renamed.meta.version).toBe(cleaning.meta.version + 1);

    const [item] = await listCategories(h.repos);
    expect(item).toMatchObject({ activityCount: 1, assetCount: 1 });
    expect(item?.category.name).toBe('Home cleaning');
  });

  it('refuses blank and duplicate names, ignoring case', async () => {
    const h = createHarness();
    must(await createCategory(h.deps, { name: 'Garden' }));
    const dup = await createCategory(h.deps, { name: 'garden ' });
    expect(!dup.ok && dup.error.issues[0]?.message).toMatch(/already exists/);
    const blank = await createCategory(h.deps, { name: '  ' });
    expect(!blank.ok && blank.error.issues[0]?.path).toBe('name');

    const other = must(await createCategory(h.deps, { name: 'Pool' }));
    const clash = await updateCategory(h.deps, { categoryId: other.id, name: 'GARDEN' });
    expect(!clash.ok && clash.error.issues[0]?.message).toMatch(/already exists/);
    // Keeping its own name is not a clash.
    must(
      await updateCategory(h.deps, { categoryId: other.id, name: 'Pool', description: 'Swimming' }),
    );
  });

  it('deletes an unused category but refuses one in use, saying what uses it', async () => {
    const h = createHarness();
    const used = must(await createCategory(h.deps, { name: 'Used' }));
    const unused = must(await createCategory(h.deps, { name: 'Unused' }));
    const a = must(
      await createActivity(h.deps, { name: 'A', type: 'routine', categoryId: used.id }),
    );
    must(await createAsset(h.deps, { name: 'Thing', categoryId: used.id }));

    const refused = await deleteCategory(h.deps, { categoryId: used.id });
    expect(!refused.ok && refused.error.message).toMatch(/1 activity and 1 asset/);
    must(await deleteCategory(h.deps, { categoryId: unused.id }));
    expect(await listCategories(h.repos)).toHaveLength(1);
    expect(a.activity.categoryId).toBe(used.id);
  });

  it('counts archived activities as use, so history is never orphaned', async () => {
    const h = createHarness();
    const cat = must(await createCategory(h.deps, { name: 'Old' }));
    const a = must(
      await createActivity(h.deps, { name: 'A', type: 'routine', categoryId: cat.id }),
    );
    must(await archiveActivity(h.deps, { activityId: a.activity.id }));
    const refused = await deleteCategory(h.deps, { categoryId: cat.id });
    expect(refused.ok).toBe(false);
  });

  it('is gentle with ids that do not exist', async () => {
    const h = createHarness();
    const r = await updateCategory(h.deps, { categoryId: 'nope' as never, name: 'X' });
    expect(!r.ok && r.error.code).toBe('not_found');
    const d = await deleteCategory(h.deps, { categoryId: 'nope' as never });
    expect(!d.ok && d.error.code).toBe('not_found');
  });
});

describe('places', () => {
  it('builds a tree and shows each place with its path', async () => {
    const h = createHarness();
    const house = must(await createPlace(h.deps, { name: 'House', kind: 'place' }));
    const kitchen = must(
      await createPlace(h.deps, { name: 'Kitchen', kind: 'room', parentId: house.id }),
    );
    must(await createPlace(h.deps, { name: 'Pantry', kind: 'area', parentId: kitchen.id }));
    must(await createPlace(h.deps, { name: 'Garage', kind: 'room' }));

    const items = await listPlaces(h.repos);
    expect(items.map((i) => [i.path, i.depth])).toEqual([
      ['Garage', 0],
      ['House', 0],
      ['House › Kitchen', 1],
      ['House › Kitchen › Pantry', 2],
    ]);
  });

  it('allows the same name under different parents but not side by side', async () => {
    const h = createHarness();
    const a = must(await createPlace(h.deps, { name: 'Upstairs' }));
    const b = must(await createPlace(h.deps, { name: 'Downstairs' }));
    must(await createPlace(h.deps, { name: 'Bathroom', parentId: a.id }));
    must(await createPlace(h.deps, { name: 'Bathroom', parentId: b.id }));
    const dup = await createPlace(h.deps, { name: 'bathroom', parentId: a.id });
    expect(!dup.ok && dup.error.issues[0]?.message).toMatch(/already a place/);
  });

  it('refuses a parent that does not exist and moves that would create a loop', async () => {
    const h = createHarness();
    const missing = await createPlace(h.deps, { name: 'X', parentId: 'nope' as never });
    expect(!missing.ok && missing.error.code).toBe('not_found');

    const house = must(await createPlace(h.deps, { name: 'House' }));
    const kitchen = must(await createPlace(h.deps, { name: 'Kitchen', parentId: house.id }));
    const pantry = must(await createPlace(h.deps, { name: 'Pantry', parentId: kitchen.id }));

    const self = await updatePlace(h.deps, {
      placeId: house.id,
      name: 'House',
      parentId: house.id,
    });
    expect(self.ok).toBe(false);
    const loop = await updatePlace(h.deps, {
      placeId: house.id,
      name: 'House',
      parentId: pantry.id,
    });
    expect(!loop.ok && loop.error.issues[0]?.message).toMatch(/inside itself/);

    // A valid move works and updates paths.
    must(await updatePlace(h.deps, { placeId: pantry.id, name: 'Pantry', parentId: house.id }));
    expect((await listPlaces(h.repos)).map((i) => i.path)).toContain('House › Pantry');
  });

  it('refuses to delete a place that is in use or has places inside it', async () => {
    const h = createHarness();
    const house = must(await createPlace(h.deps, { name: 'House' }));
    const kitchen = must(await createPlace(h.deps, { name: 'Kitchen', parentId: house.id }));
    must(await createActivity(h.deps, { name: 'Wipe', type: 'cleaning', assetId: kitchen.id }));

    const hasChild = await deletePlace(h.deps, { placeId: house.id });
    expect(!hasChild.ok && hasChild.error.message).toMatch(/1 place inside it/);
    const inUse = await deletePlace(h.deps, { placeId: kitchen.id });
    expect(!inUse.ok && inUse.error.message).toMatch(/1 activity/);

    const spare = must(await createPlace(h.deps, { name: 'Shed' }));
    must(await deletePlace(h.deps, { placeId: spare.id }));
  });
});

describe('using categories and places', () => {
  it('shows them on activities and filters by them', async () => {
    const h = createHarness();
    const cat = must(await createCategory(h.deps, { name: 'Cleaning' }));
    const house = must(await createPlace(h.deps, { name: 'House' }));
    const kitchen = must(await createPlace(h.deps, { name: 'Kitchen', parentId: house.id }));
    must(
      await createActivity(h.deps, {
        name: 'Wipe counters',
        type: 'cleaning',
        categoryId: cat.id,
        assetId: kitchen.id,
      }),
    );
    must(await createActivity(h.deps, { name: 'Pay rent', type: 'administrative' }));

    const all = await listActivities(h.repos, { now: h.clock.now() });
    const wipe = all.find((i) => i.activity.name === 'Wipe counters');
    expect(wipe).toMatchObject({ categoryName: 'Cleaning', locationPath: 'House › Kitchen' });

    expect(
      (await listActivities(h.repos, { now: h.clock.now(), categoryId: cat.id })).map(
        (i) => i.activity.name,
      ),
    ).toEqual(['Wipe counters']);
    expect(
      (await listActivities(h.repos, { now: h.clock.now(), placeId: kitchen.id })).length,
    ).toBe(1);
  });

  it('assigns and clears them when editing an activity or an asset', async () => {
    const h = createHarness();
    const cat = must(await createCategory(h.deps, { name: 'Vehicles' }));
    const place = must(await createPlace(h.deps, { name: 'Garage' }));
    const a = must(await createActivity(h.deps, { name: 'Oil', type: 'maintenance' }));
    const base = { activityId: a.activity.id, name: 'Oil', type: 'maintenance' } as const;

    const set = must(
      await updateActivity(h.deps, { ...base, categoryId: cat.id, assetId: place.id }),
    );
    expect([set.categoryId, set.assetId]).toEqual([cat.id, place.id]);
    const cleared = must(await updateActivity(h.deps, base));
    expect([cleared.categoryId, cleared.assetId]).toEqual([undefined, undefined]);

    const car = must(
      await createAsset(h.deps, { name: 'Car', categoryId: cat.id, parentId: place.id }),
    );
    expect([car.categoryId, car.parentId]).toEqual([cat.id, place.id]);
    expect((await listAssets(h.repos, { categoryId: cat.id })).length).toBe(1);
    expect((await listAssets(h.repos, { parentId: 'other' as never })).length).toBe(0);

    const moved = must(await updateAsset(h.deps, { assetId: car.id, name: 'Car' }));
    expect([moved.categoryId, moved.parentId]).toEqual([undefined, undefined]);
  });

  it('rejects a category or place that does not exist', async () => {
    const h = createHarness();
    const bad = await createAsset(h.deps, { name: 'Car', categoryId: 'nope' as never });
    expect(!bad.ok && bad.error.code).toBe('not_found');
    const bad2 = await createAsset(h.deps, { name: 'Car', parentId: 'nope' as never });
    expect(!bad2.ok && bad2.error.code).toBe('not_found');
  });
});

describe('one model for places and things', () => {
  it('keeps places out of the asset list, and an item inside a place shows where it is', async () => {
    const h = createHarness();
    const kitchen = must(await createPlace(h.deps, { name: 'Kitchen', kind: 'room' }));
    const fridge = must(await createAsset(h.deps, { name: 'Fridge', parentId: kitchen.id }));

    expect(fridge.kind).toBe('item');
    expect((await listAssets(h.repos)).map((i) => i.asset.name)).toEqual(['Fridge']);
    expect((await listAssets(h.repos))[0]?.locationPath).toBe('Kitchen');
    expect((await listAssets(h.repos, { parentId: kitchen.id })).length).toBe(1);
  });

  it("files an activity about an item under the item's place, and filters by that place", async () => {
    const h = createHarness();
    const kitchen = must(await createPlace(h.deps, { name: 'Kitchen', kind: 'room' }));
    const fridge = must(await createAsset(h.deps, { name: 'Fridge', parentId: kitchen.id }));
    must(
      await createActivity(h.deps, { name: 'Clean coils', type: 'cleaning', assetId: fridge.id }),
    );
    must(await createActivity(h.deps, { name: 'Pay rent', type: 'administrative' }));

    const [coils] = await listActivities(h.repos, { now: h.clock.now(), placeId: kitchen.id });
    expect(coils?.activity.name).toBe('Clean coils');
    expect(coils?.locationPath).toBe('Kitchen');
    expect(
      (await listActivities(h.repos, { now: h.clock.now(), placeId: kitchen.id })).length,
    ).toBe(1);
  });

  it('only lets a thing sit inside a place, never inside an item', async () => {
    const h = createHarness();
    const fridge = must(await createAsset(h.deps, { name: 'Fridge' }));
    const bad = await createAsset(h.deps, { name: 'Magnet', parentId: fridge.id });
    expect(!bad.ok && bad.error.code).toBe('validation');
    const badPlace = await createPlace(h.deps, { name: 'Shelf', parentId: fridge.id });
    expect(!badPlace.ok && badPlace.error.code).toBe('validation');
  });

  it('refuses to delete a place that still holds an item', async () => {
    const h = createHarness();
    const kitchen = must(await createPlace(h.deps, { name: 'Kitchen', kind: 'room' }));
    must(await createAsset(h.deps, { name: 'Fridge', parentId: kitchen.id }));
    const r = await deletePlace(h.deps, { placeId: kitchen.id });
    expect(!r.ok && r.error.message).toMatch(/1 asset/);
  });
});
