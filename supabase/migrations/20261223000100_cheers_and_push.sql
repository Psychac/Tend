-- Tend server schema, part 6: cheers and push (v0.2 step 21).
-- Domain SO11; tech spec TX29a, TX45, TX45a.
--
-- The first migration after the dev project was made: parts 1 to 5 are
-- fixed, so push_change and pull_scope are replaced here, each with one
-- addition (marked "cheers").

------------------------------------------------------------------------------
-- Cheers (SO11, TX29a)
------------------------------------------------------------------------------

-- A message from one member of a pairing to the other. Its own record, never
-- an entry, so it never changes a result, a streak or the pair's total.
create table cheers (
  id           uuid primary key,
  pairing_id   uuid not null,
  from_user_id uuid not null,
  to_user_id   uuid not null,
  sent_at      timestamptz not null,
  sync_xid     xid8 not null default pg_current_xact_id(),
  check (from_user_id <> to_user_id)
);
create index cheers_pairing on cheers (pairing_id);
create index cheers_sync_xid on cheers (sync_xid);
create trigger sync_stamp before insert or update on cheers
  for each row execute function sync_stamp();
-- Never changed or removed, not even by a purge: past cheers stay (SO11).
create trigger cheers_append_only before update or delete on cheers
  for each row execute function refuse_change();

-- Sent only while both are current members of the pairing (SO10: none after
-- leaving). Reads the pairing as its owner, like in_pairing.
create function can_cheer(p_pairing_id uuid, p_to uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select p_to <> auth.uid()
     and exists (select 1 from pairing_members where pairing_id = p_pairing_id
                 and user_id = auth.uid() and left_at is null)
     and exists (select 1 from pairing_members where pairing_id = p_pairing_id
                 and user_id = p_to and left_at is null);
$$;
revoke execute on function can_cheer(uuid, uuid) from public, anon;
grant execute on function can_cheer(uuid, uuid) to authenticated;

alter table cheers enable row level security;
create policy cheers_read on cheers for select
  using (auth.uid() in (from_user_id, to_user_id));
create policy cheers_insert on cheers for insert
  with check (from_user_id = auth.uid() and can_cheer(pairing_id, to_user_id));
grant select, insert on cheers to authenticated;

------------------------------------------------------------------------------
-- push and pull learn cheers
------------------------------------------------------------------------------

create or replace function push_change(p_change jsonb)
returns void language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  v_table  text := p_change ->> 'table';
  v_op     text := p_change ->> 'op';
  -- A delete comes with "data": null, a JSON null rather than SQL NULL.
  v_data   jsonb := case jsonb_typeof(p_change -> 'data')
                      when 'object' then p_change -> 'data' else '{}' end;
  v_cols   text[];
  v_list   text;
  v_set    text;
begin
  if v_op = 'call' then
    if v_data ->> 'fn' = 'purge_item' then
      perform purge_item((v_data -> 'args' ->> 'p_item_id')::uuid);
      return;
    end if;
    raise exception 'function % does not exist', v_data ->> 'fn' using errcode = '42883';
  end if;

  if v_table is null or v_table not in (
    'entries', 'item_versions', 'item_events', 'occurrence_overrides',
    'items', 'pauses', 'settings', 'categories', 'tags', 'item_tags', 'reminders',
    'cheers'
  ) then
    raise exception 'no table % to write', v_table using errcode = '42P01';
  end if;

  v_data := sync_in(v_table, v_data) || jsonb_build_object('id', p_change ->> 'id');
  v_cols := sync_columns(v_table, v_data);
  v_list := (select string_agg(quote_ident(c), ', ') from unnest(v_cols) c);

  if v_op = 'delete' then
    execute format(
      'delete from %I where id = (select id from jsonb_populate_record(null::%I, $1))',
      v_table, v_table) using v_data;

  elsif v_op = 'patch' then
    -- Only the named columns (SY4). Hidden by a policy, it changes nothing.
    v_list := (select string_agg(quote_ident(c), ', ') from unnest(v_cols) c where c <> 'id');
    if v_list is null then
      return;
    end if;
    execute format(
      'update %I set (%s) = (select %s from jsonb_populate_record(null::%I, $1)) '
      'where id = (select id from jsonb_populate_record(null::%I, $1))',
      v_table, v_list, v_list, v_table, v_table) using v_data;

  elsif v_op = 'put' and v_table in (
    'entries', 'item_versions', 'item_events', 'occurrence_overrides', 'cheers'
  ) then
    -- Append-only: a repeat is skipped, not an error (TX26, TX73).
    execute format(
      'insert into %I (%s) select %s from jsonb_populate_record(null::%I, $1) '
      'on conflict (id) do nothing',
      v_table, v_list, v_list, v_table) using v_data;

  elsif v_op = 'put' then
    -- LWW: insert, or update every column sent.
    v_set := (select string_agg(format('%I = excluded.%I', c, c), ', ')
              from unnest(v_cols) c where c <> 'id');
    execute format(
      'insert into %I (%s) select %s from jsonb_populate_record(null::%I, $1) '
      'on conflict (id) do %s',
      v_table, v_list, v_list, v_table,
      case when v_set is null then 'nothing' else 'update set ' || v_set end)
      using v_data;

  else
    raise exception 'unknown op %', v_op using errcode = '22023';
  end if;
end $$;

create or replace function pull_scope(p_uid uuid)
returns table (tbl text, id text, row_data jsonb, x xid8, g xid8)
language sql stable security definer set search_path = public, pg_temp as $$
  with acc as (
    select item_id, access, sync_xid as g,
           access in ('own', 'member') as full_access
    from item_access where user_id = p_uid
  ),
  mine as (
    select pairing_id, sync_xid as g from pairing_members where user_id = p_uid
  )
  -- Items: whole for the creator and members; a partner's without notes.
  select case when a.full_access then 'items' else 'partner_items' end,
         i.id::text,
         case when a.full_access then sync_out('items', to_jsonb(i))
              else sync_only(sync_out('items', to_jsonb(i)), array[
                'id', 'structure', 'name', 'colour', 'icon', 'timezone', 'mode',
                'created_by', 'created_at', 'preset_id']) end,
         i.sync_xid, a.g
  from items i join acc a on a.item_id = i.id
  union all
  -- Versions: whole, or a partner's without policy and extra.
  select case when a.full_access then 'item_versions' else 'partner_item_versions' end,
         v.id::text,
         case when a.full_access then sync_out('item_versions', to_jsonb(v))
              else sync_only(sync_out('item_versions', to_jsonb(v)), array[
                'id', 'item_id', 'effective_from', 'schedule', 'tracks',
                'created_at', 'created_by']) end,
         v.sync_xid, a.g
  from item_versions v join acc a on a.item_id = v.item_id
  union all
  select 'item_events', e.id::text, sync_out('item_events', to_jsonb(e)), e.sync_xid, a.g
  from item_events e join acc a on a.item_id = e.item_id and a.full_access
  union all
  select 'occurrence_overrides', o.id::text, sync_out('occurrence_overrides', to_jsonb(o)),
         o.sync_xid, a.g
  from occurrence_overrides o join acc a on a.item_id = o.item_id and a.full_access
  union all
  select 'reminders', r.id::text, sync_out('reminders', to_jsonb(r)), r.sync_xid, a.g
  from reminders r join acc a on a.item_id = r.item_id and a.full_access
  union all
  select 'item_tags', t.id, sync_out('item_tags', to_jsonb(t)), t.sync_xid, a.g
  from item_tags t join acc a on a.item_id = t.item_id and a.full_access
  union all
  -- The person's own entries, while they may read the item (TX80).
  select 'entries', e.id::text, sync_out('entries', to_jsonb(e)), e.sync_xid, a.g
  from entries e join acc a on a.item_id = e.item_id and a.full_access
  where e.user_id = p_uid
  union all
  -- Other people's shared entries, without what stays private (TX27).
  select 'shared_entries', e.id::text,
         sync_only(sync_out('entries', to_jsonb(e)), array[
           'id', 'item_id', 'user_id', 'track_id', 'op', 'amount', 'occurred_on',
           'occurred_at', 'recorded_at', 'for_period', 'level', 'slot', 'voids',
           'supersedes']),
         e.sync_xid, a.g
  from entries e join acc a on a.item_id = e.item_id
  where e.user_id <> p_uid and e.visibility = 'shared'
  union all
  -- Pauses: all of the person's, one on an item only with access.
  select 'pauses', p.id::text, sync_out('pauses', to_jsonb(p)), p.sync_xid, a.g
  from pauses p left join acc a on a.item_id = p.item_id
  where p.created_by = p_uid and (p.item_id is null or a.full_access)
  union all
  select 'settings', s.id, sync_out('settings', to_jsonb(s)), s.sync_xid, null
  from settings s where s.user_id = p_uid
  union all
  select 'categories', c.id::text, sync_out('categories', to_jsonb(c)), c.sync_xid, null
  from categories c where c.created_by = p_uid
  union all
  select 'tags', t.id::text, sync_out('tags', to_jsonb(t)), t.sync_xid, null
  from tags t where t.created_by = p_uid
  union all
  select 'item_access', ia.id, sync_out('item_access', to_jsonb(ia)), ia.sync_xid, null
  from item_access ia where ia.user_id = p_uid
  union all
  select 'item_members', m.id::text, sync_out('item_members', to_jsonb(m)), m.sync_xid, a.g
  from item_members m join acc a on a.item_id = m.item_id
  union all
  select 'pairings', p.id::text, sync_out('pairings', to_jsonb(p)), p.sync_xid, my.g
  from pairings p join mine my on my.pairing_id = p.id
  union all
  select 'pairing_members', pm.id::text, sync_out('pairing_members', to_jsonb(pm)),
         pm.sync_xid, my.g
  from pairing_members pm join mine my on my.pairing_id = pm.pairing_id
  union all
  -- Cheers: to and from the person, also after the pairing ended (SO11).
  select 'cheers', c.id::text, sync_out('cheers', to_jsonb(c)), c.sync_xid, my.g
  from cheers c join mine my on my.pairing_id = c.pairing_id
  where p_uid in (c.from_user_id, c.to_user_id)
  union all
  -- People: the person, and those they share something with; names only.
  select 'people', pr.id::text, jsonb_build_object('id', pr.id, 'display_name', pr.display_name),
         pr.sync_xid, null
  from profiles pr where pr.id = p_uid
  union all
  select 'people', pr.id::text, jsonb_build_object('id', pr.id, 'display_name', pr.display_name),
         pr.sync_xid, l.sync_xid
  from person_links l join profiles pr on pr.id = l.person_id
  where l.user_id = p_uid;
$$;

------------------------------------------------------------------------------
-- Push (TX45, TX45a)
------------------------------------------------------------------------------

-- A push tells a phone to sync, nothing more: the phone pulls and decides
-- what to show. The database asks the `push` Edge Function, which holds the
-- FCM key, through pg_net. Without pg_net (Postgres elsewhere, these tests)
-- or without push_settings, nothing is sent and sync still works, from the
-- other triggers (tech spec 9.6).
do $$
begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net is not available: push is off (%)', sqlerrm;
end $$;

-- Where the function is and the secret it expects. One row, written by the
-- project's owner in the SQL editor, never readable through the API.
create table push_settings (
  id           boolean primary key default true check (id),
  function_url text not null,
  secret       text not null
);
alter table push_settings enable row level security;
revoke all on push_settings from public, anon, authenticated;

-- Asks for one push to [p_user]'s phone, at most once per transaction: a
-- push of ten entries wakes the partner's phone once. The request carries
-- the phone's FCM token, so the function needs no access to the database;
-- a person with no token gets no push. The app registers its token at every
-- start, so a stale one is soon replaced.
create function queue_push(p_user uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_settings push_settings%rowtype;
  v_token    text;
  -- A setting's name allows no hyphens, so the uuid's are dropped.
  v_sent     text := 'tend_push.u' || replace(p_user::text, '-', '');
begin
  if p_user is null or current_setting(v_sent, true) = 'on' then
    return;
  end if;
  perform set_config(v_sent, 'on', true);
  select * into v_settings from push_settings;
  if not found or to_regproc('net.http_post') is null then
    return;
  end if;
  select push_token into v_token from profiles where id = p_user;
  if v_token is null or v_token = '' then
    return;
  end if;
  -- pg_net sends after the transaction commits, so a refused push sends
  -- nothing; and a failed send never fails the write.
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using v_settings.function_url,
          jsonb_build_object('token', v_token),
          jsonb_build_object('Content-Type', 'application/json',
                             'x-tend-push-secret', v_settings.secret);
exception when others then
  raise warning 'push to % not sent: %', p_user, sqlerrm;
end $$;
revoke execute on function queue_push(uuid) from public, anon, authenticated;

-- A cheer wakes the person it is for.
create function cheers_push() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform queue_push(new.to_user_id);
  return null;
end $$;
create trigger cheers_push after insert on cheers
  for each row execute function cheers_push();

-- A shared entry on a Together copy wakes the other people in its pairing.
-- Only new entries: a repeated one is skipped before it is inserted (TX26),
-- and nothing is sent for a missed period, which is never an entry.
create function entries_push() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
begin
  if new.visibility <> 'shared' then
    return null;
  end if;
  for r in
    select other.user_id
    from pairing_members mine
    join pairing_members other
      on other.pairing_id = mine.pairing_id
     and other.user_id <> mine.user_id
     and other.left_at is null
    where mine.item_id = new.item_id and mine.left_at is null
  loop
    perform queue_push(r.user_id);
  end loop;
  return null;
end $$;
create trigger entries_push after insert on entries
  for each row execute function entries_push();
