import 'schema_types.dart';

/// Version of the local data layout, stored in `local_state` (TX21).
/// Bump it when a data migration is added to `dataMigrations`.
const int dataVersion = 2;

/// Tend's local tables: the v0.1 Solo tables (tech spec 4.2 and 4.3), and
/// from v0.2 the outbox and the received-only tables of sync (9.2).
///
/// Declared once, in Tend's own table types (`schema_types.dart`). The schema
/// step (`applySchema`, TX21) creates and extends the real SQLite tables from
/// it, on a phone and in the tests alike. Every table also has a text `id`
/// primary key, which is not declared.
///
/// Conventions (TX14 to TX16): ids, dates, instants and enums are text,
/// booleans are integer 0 or 1, JSON is text, amounts are real.
///
/// Not enforced here: foreign keys, append-only rules and most uniqueness.
/// They are enforced in code by `tend_domain.validate` and the repositories
/// (TX17, TX32), because synced rows can arrive before what they point at.
/// The exceptions are the unique indexes declared below: an entry's
/// idempotency key (E8) and the outbox's sequence number.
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
    personColumn: 'created_by',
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
    appendOnly: true,
    personColumn: 'created_by',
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
      // Which line of the item's list was done (VR7).
      Column.text('line_id', nullable: true),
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
    appendOnly: true,
    personColumn: 'user_id',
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
    appendOnly: true,
    personColumn: 'user_id',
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
    personColumn: 'created_by',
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
    appendOnly: true,
    personColumn: 'created_by',
  ),

  // LWW per (user_id, key). The row id is "<user_id>:<key>" because every
  // table has a single text id. `value` is JSON text.
  Table('settings', [
    Column.text('user_id'),
    Column.text('key'),
    Column.text('value'),
    Column.text('updated_at'),
  ], personColumn: 'user_id'),

  Table('categories', [
    Column.text('name'),
    Column.text('color', nullable: true),
    Column.integer('sort_order'),
    Column.text('created_by'),
  ], personColumn: 'created_by'),

  Table('tags', [
    Column.text('name'),
    Column.text('created_by'),
  ], personColumn: 'created_by'),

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

  // A cheer between the two people of a pairing (SO11): the person's own,
  // sent from here, and the ones they receive, both kept. Synced and
  // append-only.
  Table(
    'cheers',
    [
      Column.text('pairing_id'),
      Column.text('from_user_id'),
      Column.text('to_user_id'),
      Column.text('sent_at'),
    ],
    indexes: [
      Index.ascending('pairing', ['pairing_id']),
    ],
    appendOnly: true,
  ),

  // Local-only tables: never synced, never exported (TX13). The period
  // cache and the scheduled-notification records can be dropped and are
  // worked out again; local_state (the device id, the signed-in account,
  // the sync cursor) and the outbox further down cannot.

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

  // The device's own settings, one row per key (the id is the key): device
  // id, data version, signed-in account, sync cursor and lease, and the
  // v0.1 move marker. Read and written through `local_state.dart`.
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
      // What it said, so a changed wording reschedules it (QS34).
      Column.text('content', nullable: true),
    ],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
  ),

  // The outbox (tech spec 9.2, TX46, TX47, TX81): unsent changes, in order.
  // Local-only, but NOT safe to drop: a row here is a change the server has
  // not acknowledged yet. Written only while an account is signed in (TX70).
  Table.localOnly(
    'sync_outbox',
    [
      Column.integer('seq'),
      Column.text('tx_id'),
      Column.text('table_name'),
      Column.text('row_id'),
      Column.text('op'),
      Column.text('data', nullable: true),
      Column.text('item_id', nullable: true),
      Column.text('created_at'),
      Column.integer('attempts'),
      Column.text('last_error', nullable: true),
      Column.text('state'),
    ],
    indexes: [
      Index.unique('seq', ['seq']),
      Index.ascending('row', ['table_name', 'row_id']),
      Index.ascending('item', ['item_id']),
      Index.ascending('tx', ['tx_id', 'state']),
    ],
  ),

  // Received-only tables (tech spec 9.2): other people's rows and rows the
  // server derives, written only by the pull and never uploaded. Kept apart
  // from the person's own tables, so Today, Everything, reminders and export
  // see only the person's own items. Columns the server may leave empty are
  // nullable here, whatever the device that wrote them does.

  // A partner's copy of a Together item, without notes (TX27).
  Table.received('partner_items', readThroughAccess: true, [
    Column.text('structure'),
    Column.text('name'),
    Column.text('colour', nullable: true),
    Column.text('icon', nullable: true),
    Column.text('timezone'),
    Column.text('mode'),
    Column.text('created_by'),
    Column.text('created_at'),
    Column.text('preset_id', nullable: true),
  ]),

  // Its versions: schedule and tracks, without policy and extra.
  Table.received(
    'partner_item_versions',
    [
      Column.text('item_id'),
      Column.text('effective_from'),
      Column.text('schedule'),
      Column.text('tracks'),
      Column.text('created_at'),
      Column.text('created_by'),
    ],
    indexes: [
      Index.ascending('item_effective', ['item_id', 'effective_from']),
    ],
    readThroughAccess: true,
  ),

  // Other people's shared entries on items the person can read, with only
  // the columns safe to share (TX27, PV1, PV2). Never the person's own
  // (TX71).
  Table.received(
    'shared_entries',
    [
      Column.text('item_id'),
      Column.text('user_id'),
      Column.text('track_id', nullable: true),
      Column.text('op'),
      Column.real('amount', nullable: true),
      Column.text('occurred_on'),
      Column.text('occurred_at', nullable: true),
      Column.text('recorded_at'),
      Column.text('for_period', nullable: true),
      Column.text('level', nullable: true),
      Column.text('slot', nullable: true),
      // Which line of the item's list was done (VR7).
      Column.text('line_id', nullable: true),
      Column.text('voids', nullable: true),
      Column.text('supersedes', nullable: true),
    ],
    indexes: [
      Index.ascending('item_occurred', ['item_id', 'occurred_on']),
    ],
    readThroughAccess: true,
  ),

  // Names of the person and of everyone they share something with. Never
  // push tokens.
  Table.received('people', [Column.text('display_name')]),

  // Who may read which item, and how (`own`, `member`, `partner`), as the
  // server derives it. The id is "<item_id>:<user_id>".
  Table.received(
    'item_access',
    [Column.text('item_id'), Column.text('user_id'), Column.text('access')],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
    grantsAccess: true,
  ),

  // Members of a Shared item (v0.3). Leaving sets left_at.
  Table.received(
    'item_members',
    [
      Column.text('item_id'),
      Column.text('user_id'),
      Column.text('role'),
      Column.text('joined_at'),
      Column.text('left_at', nullable: true),
    ],
    indexes: [
      Index.ascending('item', ['item_id']),
    ],
    readThroughAccess: true,
  ),

  // Together links (domain 12.3): the goal and round are JSON.
  Table.received('pairings', [
    Column.text('style'),
    Column.text('goal', nullable: true),
    Column.text('round', nullable: true),
    Column.text('created_at'),
  ]),

  // Each person's own copy in a pairing. Leaving sets left_at (SO10).
  Table.received(
    'pairing_members',
    [
      Column.text('pairing_id'),
      Column.text('user_id'),
      Column.text('item_id'),
      Column.text('joined_at'),
      Column.text('left_at', nullable: true),
    ],
    indexes: [
      Index.ascending('pairing', ['pairing_id']),
      Index.ascending('item', ['item_id']),
    ],
  ),
]);
