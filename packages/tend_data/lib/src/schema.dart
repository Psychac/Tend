import 'schema_types.dart';

/// Version of the local data layout, stored in `local_state` (TX21).
/// Bump it when a data migration is added to `dataMigrations`.
const int dataVersion = 1;

/// The v0.1 Solo tables (tech spec 4.2 and 4.3).
///
/// Declared once, in Tend's own table types (`schema_types.dart`). The schema
/// step (`applySchema`, TX21) creates and extends the real SQLite tables from
/// it, on a phone and in the tests alike. Every table also has a text `id`
/// primary key, which is not declared.
///
/// Conventions (TX14 to TX16): ids, dates, instants and enums are text,
/// booleans are integer 0 or 1, JSON is text, amounts are real.
///
/// Not enforced here: foreign keys, unique constraints and append-only rules.
/// They are enforced in code by `tend_domain.validate` and the repositories
/// (TX17, TX32), because synced rows can arrive before what they point at.
const Schema tendSchema = Schema([
  // Identity and presentational metadata. LWW. Archive state is derived from
  // item_events, so there is no archived_at (4.3).
  Table(
    'items',
    [
      Column.text('structure'),
      Column.text('name'),
      Column.text('notes', nullable: true),
      Column.text('category_id', nullable: true),
      Column.text('timezone'),
      Column.text('mode'),
      Column.text('created_by'),
      Column.text('created_at'),
      Column.text('preset_id', nullable: true),
      Column.text('colour'),
      Column.text('icon'),
    ],
    indexes: [
      Index.ascending('created_by', ['created_by']),
    ],
  ),

  // Immutable. schedule, tracks, policy and extra are JSON validated by the
  // domain; the database never queries inside them.
  Table(
    'item_versions',
    [
      Column.text('item_id'),
      Column.text('effective_from'),
      Column.text('schedule'),
      Column.text('tracks'),
      Column.text('policy'),
      Column.text('extra', nullable: true),
      Column.text('created_at'),
      Column.text('created_by'),
    ],
    indexes: [
      Index.ascending('item_effective', ['item_id', 'effective_from']),
    ],
  ),

  // Append-only: everything the person did.
  Table(
    'entries',
    [
      Column.text('item_id'),
      Column.text('user_id'),
      Column.text('device_id'),
      Column.text('track_id', nullable: true),
      Column.text('sub_item_id', nullable: true),
      Column.text('meter_id', nullable: true),
      Column.text('op'),
      Column.real('amount', nullable: true),
      Column.text('occurred_on'),
      Column.text('occurred_at', nullable: true),
      Column.text('recorded_at'),
      Column.text('tz'),
      Column.text('source'),
      Column.text('for_period', nullable: true),
      Column.text('level', nullable: true),
      Column.text('slot', nullable: true),
      Column.text('visibility'),
      Column.text('voids', nullable: true),
      Column.text('supersedes', nullable: true),
      Column.text('timer_session_id', nullable: true),
      Column.text('block_id', nullable: true),
      Column.text('idempotency_key'),
      Column.text('note', nullable: true),
      // CH3: maintenance record details; never used in evaluation.
      Column.text('performed_by', nullable: true),
      Column.integer('duration_seconds', nullable: true),
      Column.real('cost', nullable: true),
    ],
    indexes: [
      Index.ascending('item_occurred', ['item_id', 'occurred_on']),
      Index.ascending('item_recorded', ['item_id', 'recorded_at']),
      Index.ascending('user_recorded', ['user_id', 'recorded_at']),
      Index.unique('idempotency', ['idempotency_key']),
      Index.ascending('voids', ['voids']),
    ],
  ),

  // Append-only: archive, restore, goal status changes (L1, L5).
  Table(
    'item_events',
    [
      Column.text('item_id'),
      Column.text('kind'),
      Column.text('on_date'),
      Column.text('recorded_at'),
      Column.text('user_id'),
    ],
    indexes: [
      Index.ascending('item_recorded', ['item_id', 'recorded_at']),
    ],
  ),

  // to_date only moves earlier (L4). A null item_id means all items.
  Table(
    'pauses',
    [
      Column.text('item_id', nullable: true),
      Column.text('from_date'),
      Column.text('to_date', nullable: true),
      Column.text('created_at'),
      Column.text('created_by'),
    ],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
  ),

  // Append-only: move one occurrence (6.5).
  Table(
    'occurrence_overrides',
    [
      Column.text('item_id'),
      Column.text('original_period_start'),
      Column.text('action'),
      Column.text('new_date', nullable: true),
      Column.text('created_at'),
      Column.text('created_by'),
    ],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
  ),

  // LWW per (user_id, key). The row id is "<user_id>:<key>" because every
  // table has a single text id. `value` is JSON text.
  Table('settings', [
    Column.text('user_id'),
    Column.text('key'),
    Column.text('value'),
    Column.text('updated_at'),
  ]),

  Table('categories', [
    Column.text('name'),
    Column.text('color', nullable: true),
    Column.integer('sort_order'),
    Column.text('created_by'),
  ]),

  Table('tags', [Column.text('name'), Column.text('created_by')]),

  Table(
    'item_tags',
    [Column.text('item_id'), Column.text('tag_id')],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
  ),

  // Reminder rules (10.1). LWW metadata. `rule` is JSON for the rule kind and
  // its parameters; `repeat` and `snooze` are JSON or null.
  Table(
    'reminders',
    [
      Column.text('item_id'),
      Column.text('rule'),
      Column.text('repeat', nullable: true),
      Column.integer('only_if_unmet'),
      Column.text('snooze', nullable: true),
      Column.text('updated_at'),
    ],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
  ),

  // Local-only tables: never synced, never exported, safe to drop (TX13).

  // Closed periods only (TX19, TX20). `watermark` is computed from content.
  Table.localOnly(
    'period_cache',
    [
      Column.text('item_id'),
      Column.text('version_id'),
      Column.text('period_start'),
      Column.text('watermark'),
      Column.text('result'),
    ],
    indexes: [
      Index.ascending('lookup', ['item_id', 'version_id', 'period_start']),
    ],
  ),

  // Device id and data version. One row per key; the id is the key.
  Table.localOnly('local_state', [Column.text('key'), Column.text('value')]),

  // What the OS currently has scheduled, the source for reconciling (TX39).
  Table.localOnly(
    'scheduled_notifications',
    [
      Column.text('notification_key'),
      Column.integer('notification_id'),
      Column.text('reminder_id'),
      Column.text('item_id'),
      Column.text('occurrence_key'),
      Column.text('scheduled_for'),
    ],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
  ),
]);
