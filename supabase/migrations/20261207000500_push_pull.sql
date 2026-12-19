-- Tend server schema, part 5: the two sync calls (tech spec 9.3 and 9.4).
--
-- push applies one local transaction's changes, as the caller: RLS and the
-- triggers of part 3 judge each one, as for any API write. pull returns what
-- changed for the caller since their cursor, as the owner: it is the one
-- read path for other people's rows, so it applies the privacy rules itself.

------------------------------------------------------------------------------
-- Rows as they travel (TX14, TX16)
------------------------------------------------------------------------------

-- The columns of a synced table that a phone may write: not sync_xid, which
-- is stamped (TX75), nor received_at, which the server sets (TX28).
create function sync_columns(p_table text, p_data jsonb)
returns text[] language sql stable set search_path = public, pg_temp as $$
  select coalesce(array_agg(a.attname::text order by a.attnum), '{}')
  from pg_attribute a
  where a.attrelid = format('public.%I', p_table)::regclass
    and a.attnum > 0 and not a.attisdropped
    and a.attname not in ('sync_xid', 'received_at')
    and (p_data ? a.attname or a.attname = 'id');
$$;

-- A row from the phone, with its JSON columns read from JSON text (TX16).
create function sync_in(p_table text, p_data jsonb)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  v_column text;
  v_data jsonb := p_data;
begin
  for v_column in
    select a.attname from pg_attribute a
    where a.attrelid = format('public.%I', p_table)::regclass
      and a.attnum > 0 and not a.attisdropped and a.atttypid = 'jsonb'::regtype
  loop
    if jsonb_typeof(v_data -> v_column) = 'string' then
      v_data := jsonb_set(v_data, array[v_column], (v_data ->> v_column)::jsonb);
    end if;
  end loop;
  return v_data;
end $$;

-- A row for the phone: instants as TX14 text, JSON columns as JSON text,
-- and without the server's own columns.
create function sync_out(p_table text, p_row jsonb)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  c record;
  v_row jsonb := p_row - 'sync_xid' - 'received_at';
begin
  for c in
    select a.attname::text as name, a.atttypid as type from pg_attribute a
    where a.attrelid = format('public.%I', p_table)::regclass
      and a.attnum > 0 and not a.attisdropped
      and a.atttypid in ('timestamptz'::regtype, 'jsonb'::regtype)
  loop
    if jsonb_typeof(v_row -> c.name) is null or jsonb_typeof(v_row -> c.name) = 'null' then
      continue;
    end if;
    if c.type = 'timestamptz'::regtype then
      v_row := jsonb_set(v_row, array[c.name], to_jsonb(to_char(
        (v_row ->> c.name)::timestamptz at time zone 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')));
    else
      v_row := jsonb_set(v_row, array[c.name], to_jsonb((v_row -> c.name)::text));
    end if;
  end loop;
  return v_row;
end $$;

-- Only [p_columns] of a row: what other people may see (TX27).
create function sync_only(p_row jsonb, p_columns text[])
returns jsonb language sql immutable as $$
  select coalesce(jsonb_object_agg(key, value), '{}')
  from jsonb_each(p_row) where key = any(p_columns);
$$;

------------------------------------------------------------------------------
-- push (9.3)
------------------------------------------------------------------------------

-- One change, as the caller. A refusal raises with the SQLSTATE the phone
-- sorts into transient or permanent (TX85).
create function push_change(p_change jsonb)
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
    'items', 'pauses', 'settings', 'categories', 'tags', 'item_tags', 'reminders'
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
    'entries', 'item_versions', 'item_events', 'occurrence_overrides'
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

-- The changes of one local transaction, in order, all or none (TX72 to
-- TX74). A refusal names the change in its hint: "change <n>".
create function push(p_changes jsonb)
returns void language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  v_change jsonb;
  v_index  int := 0;
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if jsonb_typeof(p_changes) <> 'array' or jsonb_array_length(p_changes) > 500 then
    raise exception 'a push is a list of at most 500 changes' using errcode = '22023';
  end if;
  for v_change in select value from jsonb_array_elements(p_changes) loop
    begin
      perform push_change(v_change);
    exception when others then
      raise exception '%', sqlerrm using errcode = sqlstate, hint = 'change ' || v_index;
    end;
    v_index := v_index + 1;
  end loop;
end $$;

------------------------------------------------------------------------------
-- pull (9.4)
------------------------------------------------------------------------------

-- Everything the person may read, one row per local row: the local table,
-- the row as sent, the transaction that last wrote it (x) and, for rows that
-- come with access, the transaction that granted it (g). A row is sent when
-- either is in the pulled range: a grant sends history (TX80).
create function pull_scope(p_uid uuid)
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

-- The next page of what changed for the caller since [p_cursor] (null: from
-- the start), at most [p_limit] changes and never more than 1,000. Returns
-- {changes, cursor, done}, or {reset: true} when the cursor is older than
-- the removals kept (9.4, TX78, TX79).
create function pull(p_cursor text default null, p_limit int default 1000)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid       uuid := auth.uid();
  v_from      xid8 := '0';
  v_horizon   xid8 := pg_snapshot_xmin(pg_current_snapshot());
  v_after     jsonb;
  v_cursor    jsonb;
  v_changes   jsonb := '[]';
  v_count     int := 0;
  v_limit     constant int := greatest(1, least(coalesce(p_limit, 1000), 1000));
  v_last      record;
  r           record;
begin
  if v_uid is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if p_cursor is not null then
    v_cursor := p_cursor::jsonb;
    v_from := (v_cursor ->> 'from')::xid8;
    v_horizon := coalesce((v_cursor ->> 'horizon')::xid8, v_horizon);
    v_after := v_cursor -> 'after';
    -- A pull from zero, its later pages included, has missed nothing.
    if v_from > '0'::xid8
       and v_from <= (select forgotten_to from sync_retention) then
      return jsonb_build_object('reset', true);
    end if;
  end if;

  for r in
    with found as (
      select (case when s.x >= v_from and s.x < v_horizon then s.x else s.g end) as k,
             s.tbl collate "C" as tbl, s.id collate "C" as id,
             jsonb_build_object('table', s.tbl, 'row', s.row_data) as change
      from pull_scope(v_uid) s
      where (s.x >= v_from and s.x < v_horizon) or (s.g >= v_from and s.g < v_horizon)
      union all
      -- Removals sort before the rows of their transaction ('' < a table).
      select rm.sync_xid, '' collate "C", lpad(rm.id::text, 19, '0') collate "C",
             jsonb_build_object('remove', true, 'table', rm.table_name,
                                'id', rm.row_id, 'item_id', rm.item_id)
      from sync_removals rm
      where v_uid = any(rm.audience) and rm.sync_xid >= v_from and rm.sync_xid < v_horizon
    )
    select * from found f
    where v_after is null
       or (f.k, f.tbl, f.id) > ((v_after ->> 0)::xid8, (v_after ->> 1) collate "C",
                                (v_after ->> 2) collate "C")
    order by f.k, f.tbl, f.id
    limit v_limit + 1
  loop
    v_count := v_count + 1;
    exit when v_count > v_limit;
    v_changes := v_changes || jsonb_build_array(r.change);
    v_last := r;
  end loop;

  if v_count <= v_limit then
    return jsonb_build_object(
      'changes', v_changes,
      'cursor', jsonb_build_object('from', v_horizon::text)::text,
      'done', true);
  end if;
  return jsonb_build_object(
    'changes', v_changes,
    'cursor', jsonb_build_object(
      'from', v_from::text, 'horizon', v_horizon::text,
      'after', jsonb_build_array(v_last.k::text, v_last.tbl, v_last.id))::text,
    'done', false);
end $$;

revoke execute on function
  sync_columns(text, jsonb), sync_in(text, jsonb), sync_out(text, jsonb),
  sync_only(jsonb, text[]), push_change(jsonb), push(jsonb), pull_scope(uuid),
  pull(text, int)
  from public, anon;
-- push runs as the caller, so push_change and its helpers must be callable
-- by them too; pull_scope stays the owner's.
grant execute on function
  sync_columns(text, jsonb), sync_in(text, jsonb), sync_only(jsonb, text[]),
  push_change(jsonb), push(jsonb), pull(text, int)
  to authenticated;
revoke execute on function pull_scope(uuid), sync_out(text, jsonb) from authenticated;
