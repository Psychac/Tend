-- Tend server schema, part 4: change tracking for sync (tech spec 9.4,
-- TX75 to TX77). `push` and `pull` themselves follow in part 5.
--
-- A phone pulls what changed since its cursor. Two things make that
-- answerable from the tables alone:
-- * every synced row carries the transaction that last wrote it (sync_xid);
-- * a row that is gone leaves a removal behind (sync_removals), with the
--   people who could read it, since after the removal their access may be
--   gone too.

------------------------------------------------------------------------------
-- TX75: sync_xid on every synced table
------------------------------------------------------------------------------

-- Set on every insert and update, whatever the writer sent: a made-up value
-- could hide a row from everyone else's pulls.
create function sync_stamp() returns trigger
language plpgsql as $$
begin
  new.sync_xid := pg_current_xact_id();
  return new;
end $$;

do $$
declare
  t text;
begin
  foreach t in array array[
    'items', 'item_versions', 'entries', 'item_events', 'pauses',
    'occurrence_overrides', 'settings', 'categories', 'tags', 'item_tags',
    'reminders', 'profiles', 'item_members', 'pairings', 'pairing_members',
    'item_access', 'person_links'
  ] loop
    execute format(
      'alter table %I add column sync_xid xid8 not null default pg_current_xact_id()', t);
    execute format('create index %I on %I (sync_xid)', t || '_sync_xid', t);
    execute format(
      'create trigger sync_stamp before insert or update on %I '
      'for each row execute function sync_stamp()', t);
  end loop;
end $$;

------------------------------------------------------------------------------
-- TX76: removals
------------------------------------------------------------------------------

-- One row per removal a phone must apply. table_name is the phone's table
-- (`people` for a person link), or `item_purged` for a whole item. Kept 90
-- days (9.4, retention); a cursor older than the oldest kept row gets reset.
create table sync_removals (
  id         bigint generated always as identity primary key,
  sync_xid   xid8 not null default pg_current_xact_id(),
  table_name text not null,
  row_id     text not null,
  item_id    uuid,
  audience   uuid[] not null,
  created_at timestamptz not null default now()
);
create index sync_removals_sync_xid on sync_removals (sync_xid);
create index sync_removals_created_at on sync_removals (created_at);

-- Written only by the triggers and functions here; never read through the
-- API (pull reads it as its owner).
alter table sync_removals enable row level security;
revoke all on sync_removals from public, anon, authenticated;

-- The rows a person could read when one is removed. Item rows inside a
-- purge are covered by its one item_purged removal (purge_item), so they
-- record nothing; access and person links still do, as they would on
-- their own.
create function sync_record_removal() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_table    text := tg_table_name;
  v_row      text;
  v_item     uuid;
  v_audience uuid[];
begin
  case tg_table_name
    when 'settings' then
      v_row := old.id;
      v_audience := array[old.user_id];
    when 'categories', 'tags' then
      v_row := old.id::text;
      v_audience := array[old.created_by];
    when 'item_tags', 'reminders' then
      if current_setting('tend.purging', true) = 'on' then
        return null;
      end if;
      v_row := old.id::text;
      v_item := old.item_id;
      select coalesce(array_agg(user_id), '{}') into v_audience
      from item_access
      where item_id = old.item_id and access in ('own', 'member');
    when 'item_access' then
      v_row := old.id;
      v_item := old.item_id;
      v_audience := array[old.user_id];
    when 'person_links' then
      v_table := 'people';
      v_row := old.person_id::text;
      v_audience := array[old.user_id];
  end case;

  if cardinality(v_audience) > 0 then
    insert into sync_removals (table_name, row_id, item_id, audience)
    values (v_table, v_row, v_item, v_audience);
  end if;
  return null;
end $$;

-- Only these lose rows outside a purge: the LWW tables a person may delete
-- from, and the derived access tables. Pauses and items are never deleted
-- but by purge_item; the append-only tables never are.
do $$
declare
  t text;
begin
  foreach t in array array[
    'settings', 'categories', 'tags', 'item_tags', 'reminders',
    'item_access', 'person_links'
  ] loop
    execute format(
      'create trigger sync_removal after delete on %I '
      'for each row execute function sync_record_removal()', t);
  end loop;
end $$;

-- The newest transaction whose removals were forgotten. A cursor at or
-- below it may have missed some, so pull answers it with a reset (9.4).
create table sync_retention (
  id            boolean primary key default true check (id),
  forgotten_to  xid8 not null default '0'
);
insert into sync_retention default values;
alter table sync_retention enable row level security;
revoke all on sync_retention from public, anon, authenticated;

-- Forgets removals older than 90 days. Run daily by a scheduled job (pg_cron
-- on the hosted project); a phone that has been away longer gets a reset.
create function prune_sync_removals()
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_newest xid8;
begin
  with gone as (
    delete from sync_removals
    where created_at < now() - interval '90 days'
    returning sync_xid
  )
  select sync_xid into v_newest from gone order by sync_xid desc limit 1;
  if v_newest is not null then
    update sync_retention set forgotten_to = greatest(forgotten_to, v_newest);
  end if;
end $$;
revoke execute on function prune_sync_removals() from public, anon, authenticated;
