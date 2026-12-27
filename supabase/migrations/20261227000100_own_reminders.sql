-- v0.3 Shared: each person's reminders are their own (v0.3 step 7; tech spec
-- TX90, decided 26 Dec 2026).
--
-- Until now a reminder belonged to its item, so every member of a Shared
-- item would have received, edited and deleted the same rows. A reminder now
-- has an owner, known only here: a phone never sends or receives it, so
-- phones on 0.2 keep working unchanged.

------------------------------------------------------------------------------
-- The owner
------------------------------------------------------------------------------

-- Every reminder so far is on an item only its creator has. The default
-- makes a phone's insert (push runs as the caller) the caller's.
alter table reminders add column created_by uuid;
update reminders r set created_by = i.created_by from items i where i.id = r.item_id;
alter table reminders alter column created_by set default auth.uid();
alter table reminders alter column created_by set not null;

drop policy reminders_own on reminders;
create policy reminders_own on reminders for all
  using (created_by = auth.uid() and can_write_item(item_id))
  with check (created_by = auth.uid() and can_write_item(item_id));

------------------------------------------------------------------------------
-- pull: only the person's own (9.4)
------------------------------------------------------------------------------

-- As in 20261223000100, but for reminders.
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
  -- Reminders: the person's own. Whose they are stays on the server.
  select 'reminders', r.id::text, sync_out('reminders', to_jsonb(r)) - 'created_by',
         r.sync_xid, a.g
  from reminders r join acc a on a.item_id = r.item_id and a.full_access
  where r.created_by = p_uid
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

-- A deleted reminder is a removal for its owner's phones only (TX76). As in
-- 20261207000400 otherwise.
create or replace function sync_record_removal() returns trigger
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
      where item_id = old.item_id and access in ('own', 'member')
        -- A reminder is only its owner's. to_jsonb, since item_tags has no
        -- such column.
        and (tg_table_name <> 'reminders'
             or user_id = (to_jsonb(old) ->> 'created_by')::uuid);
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

------------------------------------------------------------------------------
-- Joining a Shared item copies the inviter's reminders
------------------------------------------------------------------------------

-- As in 20261207000300, plus the copy for Shared.
create or replace function accept_invite(p_token text, p_item_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_invite invites%rowtype;
  v_pairing uuid;
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  select * into v_invite from invites where token = p_token for update;
  if not found then
    raise exception 'unknown invite' using errcode = 'P0002';
  end if;
  if v_invite.used_by is not null then
    raise exception 'this invite has been used' using errcode = '23514';
  end if;
  if v_invite.expires_at <= now() then
    raise exception 'this invite has expired' using errcode = '23514';
  end if;
  if v_invite.created_by = auth.uid() then
    raise exception 'this is your own invite' using errcode = '23514';
  end if;

  if v_invite.kind = 'together' then
    if p_item_id is null or not exists (
      select 1 from items where id = p_item_id and created_by = auth.uid()
    ) then
      raise exception 'upload your own copy of the item first' using errcode = '23503';
    end if;
    if exists (select 1 from pairing_members where item_id = p_item_id and left_at is null) then
      raise exception 'your copy is already kept together with someone' using errcode = '23514';
    end if;
    select pairing_id into v_pairing
    from pairing_members where item_id = v_invite.item_id and left_at is null;
    if v_pairing is null then
      raise exception 'the inviter is no longer doing this item' using errcode = '23514';
    end if;
    insert into pairing_members (pairing_id, user_id, item_id)
    values (v_pairing, auth.uid(), p_item_id);
    update items set mode = 'together' where id = p_item_id;
  else
    insert into item_members (item_id, user_id, role)
    values (v_invite.item_id, auth.uid(), 'member')
    on conflict (item_id, user_id)
      do update set left_at = null, joined_at = now();
    -- The inviter's reminders as they are now, as the joiner's own from here
    -- on. Someone joining again keeps the ones they had.
    insert into reminders (id, item_id, rule, repeat, only_if_unmet, snooze,
                           updated_at, created_by)
    select gen_random_uuid(), r.item_id, r.rule, r.repeat, r.only_if_unmet,
           r.snooze, now(), auth.uid()
    from reminders r
    where r.item_id = v_invite.item_id and r.created_by = v_invite.created_by
      and not exists (
        select 1 from reminders mine
        where mine.item_id = v_invite.item_id and mine.created_by = auth.uid());
  end if;

  update invites set used_by = auth.uid(), used_at = now() where token = p_token;
  return jsonb_build_object('kind', v_invite.kind, 'item_id', v_invite.item_id,
                            'pairing_id', v_pairing);
end $$;
