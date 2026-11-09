import { listAssets, listCategories, listPlaces } from '@tend/application';
import { useLiveQuery } from '../hooks';

const select = 'field mt-1 block w-full max-w-md';

interface PickerProps {
  readonly label: string;
  readonly value: string;
  readonly onChange: (id: string) => void;
  /** First option, for "no choice" (e.g. "None" when editing, "All" when filtering). */
  readonly empty?: string;
  readonly className?: string;
}

/** A category dropdown. */
export function CategorySelect({ label, value, onChange, empty = 'None', className }: PickerProps) {
  const categories = useLiveQuery(({ repos }) => listCategories(repos));
  return (
    <label className="block text-sm">
      {label}
      <select
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className={className ?? select}
      >
        <option value="">{empty}</option>
        {categories.status === 'ready'
          ? categories.data.map(({ category }) => (
              <option key={category.id} value={category.id}>
                {category.name}
              </option>
            ))
          : null}
      </select>
    </label>
  );
}

/** A place dropdown, showing each place with where it sits ("House › Kitchen"). */
export function PlaceSelect({ label, value, onChange, empty = 'None', className }: PickerProps) {
  const places = useLiveQuery(({ repos }) => listPlaces(repos));
  return (
    <label className="block text-sm">
      {label}
      <select
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className={className ?? select}
      >
        <option value="">{empty}</option>
        {places.status === 'ready'
          ? places.data.map(({ place, path }) => (
              <option key={place.id} value={place.id}>
                {path}
              </option>
            ))
          : null}
      </select>
    </label>
  );
}

/**
 * Picks the one thing an activity is about: a place (clean the kitchen) or an item (service
 * the car). Both are Assets, so this is a single list in two groups.
 */
export function ThingSelect({ label, value, onChange, empty = 'None', className }: PickerProps) {
  const things = useLiveQuery(async ({ repos }) => ({
    places: await listPlaces(repos),
    items: await listAssets(repos, { includeInactive: true }),
  }));
  return (
    <label className="block text-sm">
      {label}
      <select
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className={className ?? select}
      >
        <option value="">{empty}</option>
        {things.status === 'ready' && things.data.places.length > 0 ? (
          <optgroup label="Places">
            {things.data.places.map(({ place, path }) => (
              <option key={place.id} value={place.id}>
                {path}
              </option>
            ))}
          </optgroup>
        ) : null}
        {things.status === 'ready' && things.data.items.length > 0 ? (
          <optgroup label="Assets">
            {things.data.items.map(({ asset }) => (
              <option key={asset.id} value={asset.id}>
                {asset.name}
              </option>
            ))}
          </optgroup>
        ) : null}
      </select>
    </label>
  );
}
