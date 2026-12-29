-- v1.x lists: which line of an item's list an entry was for ("Deep clean").
-- Domain spec VR7; design in docs/tend-variations.md.
--
-- Run this before a version with lists goes on a phone. Until then the server
-- drops the field without an error, and the phone loses it when its own entry
-- comes back. Phones on older versions keep working: they read only the
-- columns they know. Safe to run twice.

alter table entries add column if not exists line_id text;

-- Other people's shared entries carry it too, so everyone's list agrees. A
-- new column can only go at the end of a view.
create or replace view shared_entries as
  select e.id, e.item_id, e.user_id, e.track_id, e.op, e.amount, e.occurred_on,
         e.occurred_at, e.recorded_at, e.for_period, e.level, e.slot, e.voids,
         e.supersedes, e.line_id
  from entries e
  where e.visibility = 'shared' and can_read_item(e.item_id);

-- As in 20261227000100, plus line_id for other people's shared entries. The
-- person's own entries are sent whole, so they have it already.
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
           'occurred_at', 'recorded_at', 'for_period', 'level', 'slot', 'line_id', 'voids',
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
