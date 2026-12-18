-- Tend server schema, part 1: the v0.1 tables with Postgres types.
-- Tech spec 4.2, 4.3 and 5. Plain Postgres; the only Supabase-specific
-- dependency is auth.uid(), which self-hosted Supabase also provides.
--
-- Conventions:
-- * Ids are uuid, generated on the device (TX15). Every table has an `id`
--   column because sync moves rows by a single id (tech spec 9).
-- * Every synced table also gets `sync_xid`, in 20261207000400_sync.sql.
-- * Dates are `date`, instants are `timestamptz` (TX14).
-- * JSON the domain owns (schedule, tracks, policy, extra, rule) is jsonb and
--   never queried inside here (4.3).
-- * Integrity between rows is checked by the domain on the device (TX17); the
--   server re-checks only what matters for safety (TX25 to TX29), in
--   20261207000300_rules.sql.

create table items (
  id          uuid primary key,
  structure   text not null check (structure in ('simple', 'routine', 'goal')),
  name        text not null,
  notes       text,
  category_id uuid,
  colour      text,
  icon        text,
  timezone    text not null,
  mode        text not null default 'just_me'
              check (mode in ('just_me', 'shared', 'together')),
  created_by  uuid not null,
  created_at  timestamptz not null,
  preset_id   text
);
create index items_created_by on items (created_by);

create table item_versions (
  id             uuid primary key,
  item_id        uuid not null,
  effective_from date not null,
  schedule       jsonb not null,
  tracks         jsonb not null,
  policy         jsonb not null,
  extra          jsonb,
  created_at     timestamptz not null,
  created_by     uuid not null
);
create index item_versions_item_effective on item_versions (item_id, effective_from);

create table entries (
  id               uuid primary key,
  item_id          uuid not null,
  user_id          uuid not null,
  device_id        uuid not null,
  track_id         text,
  sub_item_id      uuid,
  meter_id         uuid,
  -- Unknown ops are kept, not refused (TX22), so there is no check here.
  op               text not null,
  amount           double precision,
  occurred_on      date not null,
  occurred_at      timestamptz,
  recorded_at      timestamptz not null,
  tz               text not null,
  source           text not null,
  for_period       date,
  level            text,
  slot             text,
  visibility       text not null default 'private'
                   check (visibility in ('private', 'shared')),
  voids            uuid,
  supersedes       uuid,
  timer_session_id uuid,
  block_id         uuid,
  idempotency_key  text not null,
  note             text,
  performed_by     text,
  duration_seconds integer,
  cost             double precision check (cost is null or cost >= 0),
  -- For diagnostics only, never an input to a result (TX28).
  received_at      timestamptz not null default now()
);
create unique index entries_idempotency on entries (idempotency_key);
create index entries_item_occurred on entries (item_id, occurred_on);
create index entries_item_recorded on entries (item_id, recorded_at);
create index entries_user_recorded on entries (user_id, recorded_at);
create index entries_voids on entries (voids);

create table item_events (
  id          uuid primary key,
  item_id     uuid not null,
  kind        text not null,
  on_date     date not null,
  recorded_at timestamptz not null,
  user_id     uuid not null
);
create index item_events_item_recorded on item_events (item_id, recorded_at);

-- A null item_id means all of the creator's items. to_date only moves
-- earlier (L4, TX29).
create table pauses (
  id         uuid primary key,
  item_id    uuid,
  from_date  date not null,
  to_date    date,
  created_at timestamptz not null,
  created_by uuid not null
);
create index pauses_item on pauses (item_id);
create index pauses_created_by on pauses (created_by);

create table occurrence_overrides (
  id                    uuid primary key,
  item_id               uuid not null,
  original_period_start date not null,
  action                text not null,
  new_date              date,
  created_at            timestamptz not null,
  created_by            uuid not null
);
create index occurrence_overrides_item on occurrence_overrides (item_id);

-- LWW per (user_id, key). The id is "<user_id>:<key>", as on the device, so
-- it is text, not uuid.
create table settings (
  id         text primary key,
  user_id    uuid not null,
  key        text not null,
  value      jsonb,
  updated_at timestamptz not null,
  unique (user_id, key),
  check (id = user_id::text || ':' || key)
);

create table categories (
  id         uuid primary key,
  name       text not null,
  color      text,
  sort_order integer,
  created_by uuid not null
);

create table tags (
  id         uuid primary key,
  name       text not null,
  created_by uuid not null
);

-- No created_by on the device; the owner is the item's creator. The id is
-- "<item_id>:<tag_id>", as on the device, so it is text, not uuid.
create table item_tags (
  id      text primary key,
  item_id uuid not null,
  tag_id  uuid not null,
  check (id = item_id::text || ':' || tag_id::text)
);
create index item_tags_item on item_tags (item_id);

create table reminders (
  id            uuid primary key,
  item_id       uuid not null,
  rule          jsonb not null,
  repeat        jsonb,
  only_if_unmet integer not null default 1 check (only_if_unmet in (0, 1)),
  snooze        jsonb,
  updated_at    timestamptz not null
);
create index reminders_item on reminders (item_id);
