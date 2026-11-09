import type { Repositories } from '@tend/contracts';
import {
  createCategory as createCategoryEntity,
  createAsset as createAssetEntity,
  isPlace,
  err,
  invariantError,
  notFoundError,
  ok,
  touch,
  validationError,
  type Category,
  type CategoryId,
  type Asset,
  type AssetId,
  type AssetKind,
  type Result,
} from '@tend/domain';
import { auditEvent, found, transact, type Deps } from './deps';

const sameName = (a: string, b: string): boolean =>
  a.trim().toLowerCase() === b.trim().toLowerCase();

const plural = (n: number, one: string, many: string): string => `${n} ${n === 1 ? one : many}`;

/** Says what is using something, for example "2 activities and 1 asset". */
function usageText(activities: number, assets: number, places = 0): string {
  const parts = [
    activities > 0 ? plural(activities, 'activity', 'activities') : '',
    assets > 0 ? plural(assets, 'asset', 'assets') : '',
    places > 0 ? plural(places, 'place inside it', 'places inside it') : '',
  ].filter(Boolean);
  return parts.length > 1
    ? `${parts.slice(0, -1).join(', ')} and ${parts.at(-1)}`
    : (parts[0] ?? '');
}

// ------------------------------------------------------------------ categories

export interface CategoryInput {
  readonly name: string;
  readonly description?: string | undefined;
}

export async function createCategory(deps: Deps, input: CategoryInput): Promise<Result<Category>> {
  return transact(deps, async (repos) => {
    const duplicate = (await repos.categories.list()).some((c) => sameName(c.name, input.name));
    if (duplicate) {
      return err(
        validationError([{ path: 'name', message: 'a category with this name already exists' }]),
      );
    }
    const created = createCategoryEntity({
      id: deps.ids.next<'Category'>(),
      ownerId: deps.ownerId,
      now: deps.clock.now(),
      ...input,
    });
    if (!created.ok) return created;
    await repos.categories.save(created.value);
    await repos.audit.add(
      auditEvent(deps, 'category', created.value.id, 'created', created.value.name),
    );
    return ok(created.value);
  });
}

export async function updateCategory(
  deps: Deps,
  input: CategoryInput & { categoryId: CategoryId },
): Promise<Result<Category>> {
  return transact(deps, async (repos) => {
    const loaded = found(
      'Category',
      input.categoryId,
      await repos.categories.getById(input.categoryId),
    );
    if (!loaded.ok) return loaded;
    const others = (await repos.categories.list()).filter((c) => c.id !== input.categoryId);
    if (others.some((c) => sameName(c.name, input.name))) {
      return err(
        validationError([{ path: 'name', message: 'a category with this name already exists' }]),
      );
    }
    const now = deps.clock.now();
    const checked = createCategoryEntity({
      id: loaded.value.id,
      ownerId: loaded.value.meta.ownerId,
      now,
      name: input.name,
      description: input.description,
    });
    if (!checked.ok) return checked;
    const updated: Category = { ...checked.value, meta: touch(loaded.value.meta, now) };
    await repos.categories.save(updated);
    await repos.audit.add(auditEvent(deps, 'category', updated.id, 'updated', updated.name));
    return ok(updated);
  });
}

/** Deletes a category nothing uses. A category in use is refused, so nothing is silently re-labelled. */
export async function deleteCategory(
  deps: Deps,
  input: { categoryId: CategoryId },
): Promise<Result<void>> {
  return transact(deps, async (repos) => {
    const loaded = found(
      'Category',
      input.categoryId,
      await repos.categories.getById(input.categoryId),
    );
    if (!loaded.ok) return loaded;
    const [activities, assets] = await Promise.all([
      repos.activities.list({ categoryId: input.categoryId, includeArchived: true }),
      repos.assets.list({ categoryId: input.categoryId }),
    ]);
    if (activities.length + assets.length > 0) {
      return err(
        invariantError(
          `${loaded.value.name} is used by ${usageText(activities.length, assets.length)}. Move them to another category first.`,
        ),
      );
    }
    await repos.categories.delete(input.categoryId);
    await repos.audit.add(
      auditEvent(deps, 'category', input.categoryId, 'deleted', loaded.value.name),
    );
    return ok(undefined);
  });
}

// ------------------------------------------------------------------ places
//
// A place is an Asset whose kind is not 'item' (see AssetKind in the domain), so a place and
// the things in it are one model: an activity can be about either, and anything can sit in a place.

export const PLACE_KINDS = ['room', 'area', 'place'] as const;

export interface PlaceInput {
  readonly name: string;
  readonly kind?: AssetKind | undefined;
  /** The place it is inside. */
  readonly parentId?: AssetId | undefined;
}

const listPlacesOnly = (repos: Repositories): Promise<Asset[]> =>
  repos.assets.list({ kinds: PLACE_KINDS });

/**
 * Checks that `parentId`, if given, is an existing place. Used wherever something is put
 * inside a place.
 */
export async function checkParentPlace(
  repos: Repositories,
  parentId: AssetId | undefined,
  selfId?: AssetId,
): Promise<Result<void>> {
  if (parentId === undefined) return ok(undefined);
  if (parentId === selfId) {
    return err(validationError([{ path: 'parentId', message: 'a place cannot be inside itself' }]));
  }
  const parent = await repos.assets.getById(parentId);
  if (!parent) return err(notFoundError('Place', parentId));
  if (!isPlace(parent.kind)) {
    return err(validationError([{ path: 'parentId', message: 'must be a place, not an item' }]));
  }
  return ok(undefined);
}

/** True if `candidate` is `id` itself or one of its descendants, so moving `id` under it would loop. */
function wouldLoop(all: readonly Asset[], id: AssetId, candidate: AssetId | undefined): boolean {
  const byId = new Map(all.map((l) => [l.id, l]));
  const seen = new Set<AssetId>();
  for (let at = candidate; at !== undefined; at = byId.get(at)?.parentId) {
    if (at === id) return true;
    if (seen.has(at)) return false; // an existing loop elsewhere; not caused by this change
    seen.add(at);
  }
  return false;
}

export async function createPlace(deps: Deps, input: PlaceInput): Promise<Result<Asset>> {
  return transact(deps, async (repos) => {
    const all = await listPlacesOnly(repos);
    const parent = await checkParentPlace(repos, input.parentId);
    if (!parent.ok) return parent;
    if (all.some((l) => l.parentId === input.parentId && sameName(l.name, input.name))) {
      return err(
        validationError([
          { path: 'name', message: 'there is already a place with this name here' },
        ]),
      );
    }
    const created = createAssetEntity({
      id: deps.ids.next<'Asset'>(),
      ownerId: deps.ownerId,
      now: deps.clock.now(),
      name: input.name,
      kind: input.kind ?? 'place',
      parentId: input.parentId,
    });
    if (!created.ok) return created;
    await repos.assets.save(created.value);
    await repos.audit.add(
      auditEvent(deps, 'place', created.value.id, 'created', created.value.name),
    );
    return ok(created.value);
  });
}

export async function updatePlace(
  deps: Deps,
  input: PlaceInput & { placeId: AssetId },
): Promise<Result<Asset>> {
  return transact(deps, async (repos) => {
    const all = await listPlacesOnly(repos);
    const loaded = found('Place', input.placeId, all.find((l) => l.id === input.placeId) ?? null);
    if (!loaded.ok) return loaded;
    const parent = await checkParentPlace(repos, input.parentId, input.placeId);
    if (!parent.ok) return parent;
    if (wouldLoop(all, input.placeId, input.parentId)) {
      return err(
        validationError([{ path: 'parentId', message: 'a place cannot be moved inside itself' }]),
      );
    }
    const clash = all.some(
      (l) =>
        l.id !== input.placeId && l.parentId === input.parentId && sameName(l.name, input.name),
    );
    if (clash) {
      return err(
        validationError([
          { path: 'name', message: 'there is already a place with this name here' },
        ]),
      );
    }
    const now = deps.clock.now();
    const checked = createAssetEntity({
      id: loaded.value.id,
      ownerId: loaded.value.meta.ownerId,
      now,
      name: input.name,
      kind: input.kind ?? loaded.value.kind,
      parentId: input.parentId,
    });
    if (!checked.ok) return checked;
    const updated: Asset = {
      ...loaded.value,
      name: checked.value.name,
      kind: checked.value.kind,
      parentId: checked.value.parentId,
      meta: touch(loaded.value.meta, now),
    };
    await repos.assets.save(updated);
    await repos.audit.add(auditEvent(deps, 'place', updated.id, 'updated', updated.name));
    return ok(updated);
  });
}

/** Deletes a place nothing uses and nothing is inside. */
export async function deletePlace(deps: Deps, input: { placeId: AssetId }): Promise<Result<void>> {
  return transact(deps, async (repos) => {
    const all = await listPlacesOnly(repos);
    const loaded = found('Place', input.placeId, all.find((l) => l.id === input.placeId) ?? null);
    if (!loaded.ok) return loaded;
    const [activities, inside] = await Promise.all([
      repos.activities.list({ assetId: input.placeId, includeArchived: true }),
      repos.assets.list({ parentId: input.placeId }),
    ]);
    const places = inside.filter((a) => isPlace(a.kind)).length;
    const items = inside.length - places;
    if (activities.length + inside.length > 0) {
      return err(
        invariantError(
          `${loaded.value.name} is in use: ${usageText(activities.length, items, places)}. Move them first.`,
        ),
      );
    }
    await repos.assets.delete(input.placeId);
    await repos.audit.add(auditEvent(deps, 'place', input.placeId, 'deleted', loaded.value.name));
    return ok(undefined);
  });
}

// ------------------------------------------------------------------ queries

/** "Kitchen › Pantry" for every place, by id. Tolerates missing parents and loops. */
export function placePaths(places: readonly Asset[]): Map<AssetId, string> {
  const byId = new Map(places.map((l) => [l.id, l]));
  const out = new Map<AssetId, string>();
  for (const place of places) {
    const names: string[] = [];
    const seen = new Set<AssetId>();
    for (
      let at: Asset | undefined = place;
      at && !seen.has(at.id);
      at = at.parentId ? byId.get(at.parentId) : undefined
    ) {
      seen.add(at.id);
      names.unshift(at.name);
    }
    out.set(place.id, names.join(' › '));
  }
  return out;
}

export interface CategoryListItem {
  readonly category: Category;
  readonly activityCount: number;
  readonly assetCount: number;
}

export async function listCategories(repos: Repositories): Promise<CategoryListItem[]> {
  const [categories, activities, assets] = await Promise.all([
    repos.categories.list(),
    repos.activities.list({ includeArchived: true }),
    repos.assets.list({}),
  ]);
  return categories
    .map((category) => ({
      category,
      activityCount: activities.filter((a) => a.categoryId === category.id).length,
      assetCount: assets.filter((a) => a.categoryId === category.id).length,
    }))
    .sort((a, b) => a.category.name.localeCompare(b.category.name));
}

export interface PlaceListItem {
  readonly place: Asset;
  /** 0 for a top-level place. */
  readonly depth: number;
  /** "Kitchen › Pantry": where it sits, for pickers and lists. */
  readonly path: string;
  /** Activities about this place itself. */
  readonly activityCount: number;
  /** Items kept in it. */
  readonly assetCount: number;
}

/** Places in tree order (each parent followed by its children), with usage counts. */
export async function listPlaces(repos: Repositories): Promise<PlaceListItem[]> {
  const [places, activities, assets] = await Promise.all([
    listPlacesOnly(repos),
    repos.activities.list({ includeArchived: true }),
    repos.assets.list({ kinds: ['item'] }),
  ]);
  const children = new Map<AssetId | undefined, Asset[]>();
  for (const l of places) {
    const key = places.some((p) => p.id === l.parentId) ? l.parentId : undefined; // orphans become top level
    children.set(key, [...(children.get(key) ?? []), l]);
  }
  const out: PlaceListItem[] = [];
  const visit = (
    parent: AssetId | undefined,
    depth: number,
    trail: string[],
    seen: Set<string>,
  ) => {
    const siblings = (children.get(parent) ?? []).sort((a, b) => a.name.localeCompare(b.name));
    for (const place of siblings) {
      if (seen.has(place.id)) continue;
      seen.add(place.id);
      const path = [...trail, place.name];
      out.push({
        place,
        depth,
        path: path.join(' › '),
        activityCount: activities.filter((a) => a.assetId === place.id).length,
        assetCount: assets.filter((a) => a.parentId === place.id).length,
      });
      visit(place.id, depth + 1, path, seen);
    }
  };
  visit(undefined, 0, [], new Set());
  return out;
}
