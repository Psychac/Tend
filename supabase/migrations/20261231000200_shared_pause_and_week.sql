-- v1.x: on a Shared item, a pause is for everyone on it (domain spec L2c), and
-- its weeks start as they do for whoever made it (SC1a).
--
-- Run it before or after the phones update: an older app takes the rows and
-- shows the pause. Safe to run twice.

-- Everyone who may write the item reads its pauses and may end one: the end
-- only moves earlier, and nothing else changes (pauses_before_update). A pause
-- of everything stays the person's own.
drop policy if exists pauses_own on pauses;
drop policy if exists pauses_read on pauses;
drop policy if exists pauses_insert on pauses;
drop policy if exists pauses_update on pauses;
create policy pauses_read on pauses for select using (
  case when item_id is null then created_by = auth.uid() else can_write_item(item_id) end
);
create policy pauses_insert on pauses for insert with check (
  created_by = auth.uid() and (item_id is null or can_write_item(item_id))
);
create policy pauses_update on pauses for update using (
  case when item_id is null then created_by = auth.uid() else can_write_item(item_id) end
);

-- A pause on a Shared item, or its end, wakes the other members (TX45), so
-- their reminders stop or come back. Never the one who did it.
create or replace function pauses_push() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
begin
  for r in
    select m.user_id from item_members m
    where m.item_id = new.item_id
      and m.user_id is distinct from auth.uid()
      and m.left_at is null
  loop
    perform queue_push(r.user_id);
  end loop;
  return null;
end $$;
revoke execute on function pauses_push() from public, anon, authenticated;
drop trigger if exists pauses_push_insert on pauses;
create trigger pauses_push_insert after insert on pauses
  for each row when (new.item_id is not null) execute function pauses_push();
drop trigger if exists pauses_push_end on pauses;
create trigger pauses_push_end after update on pauses
  for each row when (new.item_id is not null and old.to_date is distinct from new.to_date)
  execute function pauses_push();

-- As in 20261229000100, plus the two above.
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
  ),
  -- Who made the items the person is a member of, and since when.
  makers as (
    select distinct on (i.created_by) i.created_by as user_id, a.g
    from acc a join items i on i.id = a.item_id
    where a.access = 'member'
    order by i.created_by, a.g desc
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
           'occurred_at', 'recorded_at', 'for_period', 'level', 'slot', 'line_id', 'voids',
           'supersedes']),
         e.sync_xid, a.g
  from entries e join acc a on a.item_id = e.item_id
  where e.user_id <> p_uid and e.visibility = 'shared'
  union all
  -- Pauses: on an item, everyone's, with access; of everything, their own.
  select 'pauses', p.id::text, sync_out('pauses', to_jsonb(p)), p.sync_xid, a.g
  from pauses p left join acc a on a.item_id = p.item_id
  where a.full_access or (p.item_id is null and p.created_by = p_uid)
  union all
  select 'settings', s.id, sync_out('settings', to_jsonb(s)), s.sync_xid, null
  from settings s where s.user_id = p_uid
  union all
  -- The week start of who made an item shared with the person, no more.
  select 'settings', s.id, sync_out('settings', to_jsonb(s)), s.sync_xid, m.g
  from settings s join makers m on m.user_id = s.user_id
  where s.user_id <> p_uid and s.key in ('weekStart', 'weekStartChanges')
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

-- What was written before this goes out with the next pull: a phone asks only
-- for what changed since its last.
update pauses set to_date = to_date
where item_id in (select item_id from item_members);
update settings set value = value
where key in ('weekStart', 'weekStartChanges')
  and user_id in (select i.created_by from items i join item_members m on m.item_id = i.id);
