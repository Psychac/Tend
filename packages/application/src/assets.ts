import type { Repositories } from '@tend/contracts';
import {
  createAsset as createAssetEntity,
  err,
  invariantError,
  notFoundError,
  ok,
  addDays,
  parseLocalDate,
  replacementDueOn,
  touch,
  validationError,
  type Asset,
  type AssetId,
  type AssetCondition,
  type AssetStatus,
  type CategoryId,
  type LocalDate,
  type Measurement,
  type Money,
  type Result,
} from '@tend/domain';
import { auditEvent, found, transact, type Deps } from './deps';
import { checkParentPlace, PLACE_KINDS, placePaths } from './organise';

export interface CreateAssetInput {
  readonly name: string;
  readonly categoryId?: CategoryId | undefined;
  /** The place it sits in. */
  readonly parentId?: AssetId | undefined;
  readonly notes?: string | undefined;
  readonly vendor?: string | undefined;
  /** YYYY-MM-DD */
  readonly purchaseDate?: string | undefined;
  readonly purchasePrice?: Money | undefined;
  /** YYYY-MM-DD */
  readonly warrantyExpiresOn?: string | undefined;
  /** Whole years it is expected to last from the purchase date. */
  readonly expectedLifeYears?: number | undefined;
  readonly condition?: AssetCondition | undefined;
}

function optionalDate(path: string, raw: string | undefined): Result<LocalDate | undefined> {
  if (raw === undefined || raw === '') return ok(undefined);
  const parsed = parseLocalDate(raw);
  return parsed.ok
    ? ok(parsed.value)
    : err(validationError([{ path, message: 'must be a valid date (YYYY-MM-DD)' }]));
}

export async function createAsset(deps: Deps, input: CreateAssetInput): Promise<Result<Asset>> {
  return transact(deps, async (repos) => {
    const purchaseDate = optionalDate('purchaseDate', input.purchaseDate);
    if (!purchaseDate.ok) return purchaseDate;
    const warrantyExpiresOn = optionalDate('warrantyExpiresOn', input.warrantyExpiresOn);
    if (!warrantyExpiresOn.ok) return warrantyExpiresOn;

    if (input.categoryId && !(await repos.categories.getById(input.categoryId))) {
      return err(notFoundError('Category', input.categoryId));
    }
    const parent = await checkParentPlace(repos, input.parentId);
    if (!parent.ok) return parent;

    const created = createAssetEntity({
      id: deps.ids.next<'Asset'>(),
      ownerId: deps.ownerId,
      now: deps.clock.now(),
      name: input.name,
      categoryId: input.categoryId,
      parentId: input.parentId,
      purchase: {
        date: purchaseDate.value,
        price: input.purchasePrice,
        vendor: input.vendor?.trim() || undefined,
      },
      warranty: warrantyExpiresOn.value ? { expiresOn: warrantyExpiresOn.value } : undefined,
      expectedLifeYears: input.expectedLifeYears,
      condition: input.condition,
      notes: input.notes,
    });
    if (!created.ok) return created;

    await repos.assets.save(created.value);
    await repos.audit.add(
      auditEvent(deps, 'asset', created.value.id, 'created', created.value.name),
    );
    return ok(created.value);
  });
}

/** Moves an asset between active, in storage, retired and disposed. History is kept. */
export async function setAssetStatus(
  deps: Deps,
  input: { assetId: Asset['id']; status: AssetStatus },
): Promise<Result<Asset>> {
  return transact(deps, async (repos) => {
    const loaded = found('Asset', input.assetId, await repos.assets.getById(input.assetId));
    if (!loaded.ok) return loaded;
    if (loaded.value.status === input.status) {
      return err(invariantError(`Asset is already ${input.status.replace('_', ' ')}`));
    }
    const updated: Asset = {
      ...loaded.value,
      meta: touch(loaded.value.meta, deps.clock.now()),
      status: input.status,
    };
    await repos.assets.save(updated);
    await repos.audit.add(
      auditEvent(deps, 'asset', updated.id, 'updated', `${updated.name}: ${input.status}`),
    );
    return ok(updated);
  });
}

export interface AssetListItem {
  readonly asset: Asset;
  readonly categoryName?: string | undefined;
  /** "House › Garage" */
  readonly locationPath?: string | undefined;
  readonly activityCount: number;
  /** The most recent numeric reading for each meter on this asset. */
  readonly latestReadings: readonly Measurement[];
}

export interface AssetListOptions {
  readonly search?: string | undefined;
  readonly categoryId?: CategoryId | undefined;
  /** Only things kept in this place. */
  readonly parentId?: AssetId | undefined;
  /** Include retired and disposed assets. Off by default. */
  readonly includeInactive?: boolean | undefined;
}

export async function listAssets(
  repos: Repositories,
  options: AssetListOptions = {},
): Promise<AssetListItem[]> {
  const [assets, activities, categories, places] = await Promise.all([
    repos.assets.list({
      kinds: ['item'],
      search: options.search,
      categoryId: options.categoryId,
      parentId: options.parentId,
    }),
    repos.activities.list({}),
    repos.categories.list(),
    repos.assets.list({ kinds: PLACE_KINDS }),
  ]);
  const categoryName = new Map(categories.map((c) => [c.id, c.name]));
  const paths = placePaths(places);
  const visible = assets.filter(
    (a) => options.includeInactive || a.status === 'active' || a.status === 'in_storage',
  );
  return Promise.all(
    visible.map(async (asset) => {
      const readings = await repos.measurements.list({ assetId: asset.id });
      const latest = new Map<string, Measurement>();
      for (const m of readings) {
        // Newest first, so the first one seen per key is the latest.
        if (m.value.kind === 'numeric' && !latest.has(m.key)) latest.set(m.key, m);
      }
      return {
        asset,
        categoryName: asset.categoryId ? categoryName.get(asset.categoryId) : undefined,
        locationPath: asset.parentId ? paths.get(asset.parentId) : undefined,
        activityCount: activities.filter((a) => a.assetId === asset.id).length,
        latestReadings: [...latest.values()],
      };
    }),
  );
}

export type ReplacementReason = 'overdue' | 'due_soon' | 'poor_condition';

export interface ReplacementPlanItem {
  readonly asset: Asset;
  readonly replaceOn?: LocalDate | undefined;
  readonly reasons: readonly ReplacementReason[];
  readonly locationPath?: string | undefined;
}

/**
 * Active assets that need replacing soon: past their expected life, reaching it within
 * `withinDays`, or in poor condition. Soonest first; computed on demand, nothing is stored.
 */
export async function listReplacementPlan(
  repos: Repositories,
  options: { today: LocalDate; withinDays?: number | undefined },
): Promise<ReplacementPlanItem[]> {
  const horizon = addDays(options.today, options.withinDays ?? 365);
  const [assets, places] = await Promise.all([
    repos.assets.list({ kinds: ['item'] }),
    repos.assets.list({ kinds: PLACE_KINDS }),
  ]);
  const paths = placePaths(places);
  const items: ReplacementPlanItem[] = [];
  for (const asset of assets) {
    if (asset.status !== 'active' && asset.status !== 'in_storage') continue;
    const replaceOn = replacementDueOn(asset);
    const reasons: ReplacementReason[] = [];
    if (replaceOn && replaceOn < options.today) reasons.push('overdue');
    else if (replaceOn && replaceOn <= horizon) reasons.push('due_soon');
    if (asset.condition === 'poor') reasons.push('poor_condition');
    if (reasons.length === 0) continue;
    items.push({
      asset,
      replaceOn,
      reasons,
      locationPath: asset.parentId ? paths.get(asset.parentId) : undefined,
    });
  }
  // Dated items first, soonest first; undated (poor condition only) after, by name.
  return items.sort((a, b) =>
    a.replaceOn && b.replaceOn
      ? a.replaceOn.localeCompare(b.replaceOn)
      : a.replaceOn
        ? -1
        : b.replaceOn
          ? 1
          : a.asset.name.localeCompare(b.asset.name),
  );
}
