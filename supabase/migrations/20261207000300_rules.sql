-- Tend server schema, part 3: server-side rules (tech spec 5, TX25 to TX29),
-- derived access, invite and leave functions, and row-level security.
--
-- Who can do what is decided by RLS, which the service role bypasses. Data
-- rules (append-only, void, pause end, idempotency, fixed identity) are
-- triggers, which apply to everyone.
--
-- `push` runs as the caller, so RLS and the triggers here judge every
-- upload. `pull` runs as its owner and applies the privacy rules itself
-- (tech spec 9.4); RLS also guards the rest of the Supabase API.

------------------------------------------------------------------------------
-- Derived access: item_access and person_links
------------------------------------------------------------------------------

-- Who may see whom: one row per (user, other person) who share an item or an
-- active pairing. pull uses it to send profile names (`people`).
create table person_links (
  id        text primary key,  -- "<user_id>:<person_id>"
  user_id   uuid not null,
  person_id uuid not null
);
create index person_links_user on person_links (user_id);

-- Both refreshes change only the rows that differ (TX77): a row deleted and
-- inserted again would reach every phone as a revoke and a grant, and the
-- phone would forget the item and pull its whole history again.

-- The person links that should exist for anyone in p_users.
create function wanted_person_links(p_users uuid[])
returns table (id text, user_id uuid, person_id uuid)
language sql stable security definer set search_path = public, pg_temp as $$
  select distinct a.user_id::text || ':' || b.user_id::text, a.user_id, b.user_id
  from item_access a
  join item_access b on b.item_id = a.item_id and b.user_id <> a.user_id
  where a.user_id = any(p_users) or b.user_id = any(p_users);
$$;

create function refresh_person_links(p_users uuid[])
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  delete from person_links l
  where (l.user_id = any(p_users) or l.person_id = any(p_users))
    and l.id not in (select w.id from wanted_person_links(p_users) w);
  insert into person_links (id, user_id, person_id)
  select w.id, w.user_id, w.person_id from wanted_person_links(p_users) w
  on conflict (id) do nothing;
end $$;

-- Who should have which access to one item: its creator, the active members
-- of a Shared item, and the other people in an active pairing it is part
-- of. One row per person; the strongest access wins.
create function wanted_item_access(p_item_id uuid)
returns table (user_id uuid, access text)
language sql stable security definer set search_path = public, pg_temp as $$
  select distinct on (w.user_id) w.user_id, w.access
  from (
    select i.created_by as user_id, 'own' as access, 1 as rank
    from items i where i.id = p_item_id
    union all
    select m.user_id, 'member', 2
    from item_members m
    where m.item_id = p_item_id and m.left_at is null
    union all
    select other.user_id, 'partner', 3
    from pairing_members mine
    join pairing_members other
      on other.pairing_id = mine.pairing_id
     and other.user_id <> mine.user_id
     and other.left_at is null
    where mine.item_id = p_item_id and mine.left_at is null
  ) w
  order by w.user_id, w.rank;
$$;

-- Brings item_access for one item in line with wanted_item_access, then the
-- person links of everyone it touches.
create function refresh_item_access(p_item_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  touched uuid[];
begin
  select coalesce(array_agg(user_id), '{}') into touched
  from item_access where item_id = p_item_id;

  delete from item_access a
  where a.item_id = p_item_id
    and a.user_id not in (select w.user_id from wanted_item_access(p_item_id) w);

  insert into item_access (id, item_id, user_id, access)
  select p_item_id::text || ':' || w.user_id::text, p_item_id, w.user_id, w.access
  from wanted_item_access(p_item_id) w
  on conflict (id) do update set access = excluded.access
  where item_access.access is distinct from excluded.access;

  select touched || coalesce(array_agg(user_id), '{}') into touched
  from item_access where item_id = p_item_id;

  perform refresh_person_links(touched);
end $$;

create function items_refresh_access() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform refresh_item_access(coalesce(new.id, old.id));
  return null;
end $$;
create trigger items_access after insert or delete on items
  for each row execute function items_refresh_access();

create function item_members_refresh_access() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform refresh_item_access(coalesce(new.item_id, old.item_id));
  return null;
end $$;
create trigger item_members_access after insert or update or delete on item_members
  for each row execute function item_members_refresh_access();

-- A change to one member of a pairing changes what every member's item
-- shares, so refresh them all.
create function pairing_members_refresh_access() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
begin
  for r in
    select item_id from pairing_members
    where pairing_id = coalesce(new.pairing_id, old.pairing_id)
  loop
    perform refresh_item_access(r.item_id);
  end loop;
  if tg_op = 'DELETE' then
    perform refresh_item_access(old.item_id);
  end if;
  return null;
end $$;
create trigger pairing_members_access after insert or update or delete on pairing_members
  for each row execute function pairing_members_refresh_access();

create function can_read_item(p_item_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from item_access where item_id = p_item_id and user_id = auth.uid()
  );
$$;

-- Partners read; only the creator and Shared members write.
create function can_write_item(p_item_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from item_access
    where item_id = p_item_id and user_id = auth.uid() and access in ('own', 'member')
  );
$$;

------------------------------------------------------------------------------
-- Data rules (triggers)
------------------------------------------------------------------------------

-- TX25: append-only tables refuse UPDATE and DELETE except inside purge_item,
-- which sets tend.purging for its own transaction.
create function refuse_change() returns trigger
language plpgsql as $$
begin
  if current_setting('tend.purging', true) = 'on' and tg_op = 'DELETE' then
    return old;
  end if;
  raise exception '% is append-only', tg_table_name using errcode = '42501';
end $$;

create trigger entries_append_only before update or delete on entries
  for each row execute function refuse_change();
create trigger item_versions_append_only before update or delete on item_versions
  for each row execute function refuse_change();
create trigger occurrence_overrides_append_only before update or delete on occurrence_overrides
  for each row execute function refuse_change();
create trigger item_events_append_only before update or delete on item_events
  for each row execute function refuse_change();

-- TX26: a repeated entry is a no-op, not an error (E8). A void retracts only
-- the same user's entry, and never another void (SY3, E5).
create function entries_before_insert() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  target entries%rowtype;
begin
  if exists (
    select 1 from entries where id = new.id or idempotency_key = new.idempotency_key
  ) then
    return null;
  end if;

  if new.op = 'void' then
    if new.voids is null then
      raise exception 'a void must name the entry it retracts' using errcode = '23514';
    end if;
    select * into target from entries where id = new.voids;
    if not found then
      raise exception 'void of unknown entry %', new.voids using errcode = '23503';
    end if;
    if target.user_id <> new.user_id then
      raise exception 'a void may only retract the same user''s entry' using errcode = '42501';
    end if;
    if target.op = 'void' then
      raise exception 'a void cannot retract a void' using errcode = '23514';
    end if;
  end if;

  new.received_at := now();
  return new;
end $$;
create trigger entries_insert before insert on entries
  for each row execute function entries_before_insert();

-- TX29 and L4: a pause's end only moves earlier. A later or removed end is
-- ignored, not refused, so two devices settle on the earliest. Nothing else
-- about a pause changes.
create function pauses_before_update() returns trigger
language plpgsql as $$
begin
  new.item_id := old.item_id;
  new.from_date := old.from_date;
  new.created_at := old.created_at;
  new.created_by := old.created_by;
  if old.to_date is not null and (new.to_date is null or new.to_date > old.to_date) then
    new.to_date := old.to_date;
  end if;
  return new;
end $$;
create trigger pauses_update before update on pauses
  for each row execute function pauses_before_update();

-- An item's identity is fixed at creation (U1, T5). Metadata is LWW.
create function items_before_update() returns trigger
language plpgsql as $$
begin
  new.id := old.id;
  new.structure := old.structure;
  new.timezone := old.timezone;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  return new;
end $$;
create trigger items_update before update on items
  for each row execute function items_before_update();

create function items_refuse_delete() returns trigger
language plpgsql as $$
begin
  if current_setting('tend.purging', true) = 'on' then
    return old;
  end if;
  raise exception 'items are removed only by purge_item' using errcode = '42501';
end $$;
create trigger items_delete before delete on items
  for each row execute function items_refuse_delete();

------------------------------------------------------------------------------
-- Functions the app calls
------------------------------------------------------------------------------

-- Ends a pairing for everyone in it: each copy becomes a just_me item and
-- keeps its history (SO10). The others see "left".
create function end_pairing(p_pairing_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update items set mode = 'just_me'
  where id in (
    select item_id from pairing_members
    where pairing_id = p_pairing_id and left_at is null
  );
  update pairing_members set left_at = now()
  where pairing_id = p_pairing_id and left_at is null;
end $$;
revoke execute on function end_pairing(uuid) from public;

-- L3, TX23, TX24: delete an item and all its rows. Only its creator may.
-- A Together copy leaves its pairing first. An item the server never had is
-- already purged: the phone sends a purge even for an item it made and
-- purged before uploading it (tech spec 9.3).
create function purge_item(p_item_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
begin
  if not exists (select 1 from items where id = p_item_id) then
    return;
  end if;
  if not exists (select 1 from items where id = p_item_id and created_by = auth.uid()) then
    raise exception 'only the creator may purge an item' using errcode = '42501';
  end if;

  for r in
    select pairing_id from pairing_members where item_id = p_item_id and left_at is null
  loop
    perform end_pairing(r.pairing_id);
  end loop;

  -- One removal tells every phone that holds the item to delete it and all
  -- its rows (TX76); the deletes below record nothing more for its rows.
  -- Their access rows go when the item does, and record their own removals.
  insert into sync_removals (table_name, row_id, item_id, audience)
  select 'item_purged', p_item_id::text, p_item_id, array_agg(user_id)
  from item_access where item_id = p_item_id
  having count(*) > 0;

  perform set_config('tend.purging', 'on', true);
  delete from entries where item_id = p_item_id;
  delete from item_versions where item_id = p_item_id;
  delete from item_events where item_id = p_item_id;
  delete from occurrence_overrides where item_id = p_item_id;
  delete from pauses where item_id = p_item_id;
  delete from reminders where item_id = p_item_id;
  delete from item_tags where item_id = p_item_id;
  delete from item_members where item_id = p_item_id;
  delete from invites where item_id = p_item_id;
  delete from items where id = p_item_id;
  perform set_config('tend.purging', 'off', true);
end $$;

-- Make an invite for one of the caller's own items (tech spec 9.4). For
-- Together, this starts the pairing with the caller's copy and the goal.
-- Returns the token for the link.
create function create_invite(p_item_id uuid, p_kind text, p_goal jsonb default null)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_item items%rowtype;
  v_pairing uuid;
  v_token text;
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  select * into v_item from items where id = p_item_id and created_by = auth.uid();
  if not found then
    raise exception 'only the item''s creator may invite' using errcode = '42501';
  end if;

  if p_kind = 'together' then
    if v_item.mode = 'shared' then
      raise exception 'an item is never both shared and together (SO1)' using errcode = '23514';
    end if;
    select pairing_id into v_pairing
    from pairing_members where item_id = p_item_id and left_at is null;
    if v_pairing is null then
      insert into pairings (style, goal) values ('collaborate', p_goal)
      returning id into v_pairing;
      insert into pairing_members (pairing_id, user_id, item_id)
      values (v_pairing, auth.uid(), p_item_id);
    elsif (select count(*) from pairing_members
           where pairing_id = v_pairing and left_at is null) >= 2 then
      raise exception 'this item is already kept together with someone' using errcode = '23514';
    end if;
    update items set mode = 'together' where id = p_item_id;
  elsif p_kind = 'shared' then
    if v_item.mode = 'together' then
      raise exception 'an item is never both shared and together (SO1)' using errcode = '23514';
    end if;
    insert into item_members (item_id, user_id, role)
    values (p_item_id, auth.uid(), 'creator')
    on conflict (item_id, user_id) do nothing;
    update items set mode = 'shared' where id = p_item_id;
  else
    raise exception 'unknown invite kind %', p_kind using errcode = '22023';
  end if;

  v_token := replace(gen_random_uuid()::text, '-', '');
  insert into invites (token, kind, item_id, created_by)
  values (v_token, p_kind, p_item_id, auth.uid());
  return v_token;
end $$;

-- What the invited person sees before joining (InviteAccept): who invites,
-- the item and its schedule, and whether the invite still works. Works
-- before sign-in, for anyone holding the token.
create function invite_preview(p_token text)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_invite invites%rowtype;
  v_result jsonb;
begin
  select * into v_invite from invites where token = p_token;
  if not found then
    return jsonb_build_object('state', 'unknown');
  end if;

  select jsonb_build_object(
    'state', case
      when v_invite.used_by is not null then 'used'
      when v_invite.expires_at <= now() then 'expired'
      when v_invite.created_by = auth.uid() then 'own'
      else 'open' end,
    'kind', v_invite.kind,
    'expires_at', v_invite.expires_at,
    'inviter', (select display_name from profiles where id = v_invite.created_by),
    'item', jsonb_build_object(
      'name', i.name, 'colour', i.colour, 'icon', i.icon, 'structure', i.structure,
      'timezone', i.timezone, 'preset_id', i.preset_id),
    'version', (
      select jsonb_build_object('schedule', v.schedule, 'tracks', v.tracks)
      from item_versions v where v.item_id = i.id
      order by v.effective_from desc, v.created_at desc limit 1),
    'goal', (
      select p.goal from pairing_members pm join pairings p on p.id = pm.pairing_id
      where pm.item_id = i.id and pm.left_at is null limit 1)
  ) into v_result
  from items i where i.id = v_invite.item_id;

  return coalesce(v_result, jsonb_build_object('state', 'unknown'));
end $$;

-- Join through an invite. For Together, p_item_id is the caller's own copy,
-- already uploaded; for Shared it is not used.
create function accept_invite(p_token text, p_item_id uuid default null)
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
  end if;

  update invites set used_by = auth.uid(), used_at = now() where token = p_token;
  return jsonb_build_object('kind', v_invite.kind, 'item_id', v_invite.item_id,
                            'pairing_id', v_pairing);
end $$;

-- Leave a Together pairing quietly (SO2, SO10).
create function leave_pairing(p_pairing_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not exists (
    select 1 from pairing_members
    where pairing_id = p_pairing_id and user_id = auth.uid() and left_at is null
  ) then
    raise exception 'not in this pairing' using errcode = '42501';
  end if;
  perform end_pairing(p_pairing_id);
end $$;

-- Leave a Shared item (SO2). The creator purges instead (L3).
create function leave_item(p_item_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update item_members set left_at = now()
  where item_id = p_item_id and user_id = auth.uid() and role = 'member' and left_at is null;
  if not found then
    raise exception 'not a member of this item' using errcode = '42501';
  end if;
end $$;

------------------------------------------------------------------------------
-- Row-level security and grants
------------------------------------------------------------------------------

alter table items                enable row level security;
alter table item_versions        enable row level security;
alter table entries              enable row level security;
alter table item_events          enable row level security;
alter table pauses               enable row level security;
alter table occurrence_overrides enable row level security;
alter table settings             enable row level security;
alter table categories           enable row level security;
alter table tags                 enable row level security;
alter table item_tags            enable row level security;
alter table reminders            enable row level security;
alter table profiles             enable row level security;
alter table item_members         enable row level security;
alter table pairings             enable row level security;
alter table pairing_members      enable row level security;
alter table invites              enable row level security;
alter table item_access          enable row level security;
alter table person_links         enable row level security;

-- Items: the creator and Shared members read and write through the API.
-- Partners read a partner's copy only through pull (without notes) or the
-- partner_items view below.
-- The creator is named too: an upsert must pass this for its new row, before
-- the trigger that grants access has run.
create policy items_read on items for select
  using (created_by = auth.uid() or can_write_item(id));
create policy items_insert on items for insert with check (created_by = auth.uid());
create policy items_update on items for update using (can_write_item(id));

create policy item_versions_read on item_versions for select using (can_read_item(item_id));
create policy item_versions_insert on item_versions for insert
  with check (created_by = auth.uid() and can_write_item(item_id));

create policy item_events_read on item_events for select using (can_read_item(item_id));
create policy item_events_insert on item_events for insert
  with check (user_id = auth.uid() and can_write_item(item_id));

create policy occurrence_overrides_read on occurrence_overrides for select
  using (can_read_item(item_id));
create policy occurrence_overrides_insert on occurrence_overrides for insert
  with check (created_by = auth.uid() and can_write_item(item_id));

-- Entries (TX26, TX27): a user reads their own here; other people's shared
-- entries only through shared_entries, which leaves out notes and costs.
create policy entries_read on entries for select using (user_id = auth.uid());
create policy entries_insert on entries for insert
  with check (user_id = auth.uid() and can_write_item(item_id));

create policy pauses_own on pauses for all
  using (created_by = auth.uid())
  with check (created_by = auth.uid() and (item_id is null or can_write_item(item_id)));

create policy settings_own on settings for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy categories_own on categories for all
  using (created_by = auth.uid()) with check (created_by = auth.uid());
create policy tags_own on tags for all
  using (created_by = auth.uid()) with check (created_by = auth.uid());

create policy item_tags_own on item_tags for all
  using (can_write_item(item_id)) with check (can_write_item(item_id));
create policy reminders_own on reminders for all
  using (can_write_item(item_id)) with check (can_write_item(item_id));

-- Profiles: anyone the caller shares something with. push_token is not
-- granted for reading at all (see grants).
create policy profiles_read on profiles for select using (
  id = auth.uid()
  or exists (select 1 from person_links where user_id = auth.uid() and person_id = profiles.id)
);
create policy profiles_insert on profiles for insert with check (id = auth.uid());
create policy profiles_update on profiles for update using (id = auth.uid());

-- Membership and pairings are read here and changed only by the functions.
create policy item_members_read on item_members for select using (can_read_item(item_id));
-- in_pairing reads pairing_members as its owner; a policy on pairing_members
-- that queried the table directly would recurse.
create function in_pairing(p_pairing_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from pairing_members where pairing_id = p_pairing_id and user_id = auth.uid()
  );
$$;
create policy pairings_read on pairings for select using (in_pairing(id));
create policy pairing_members_read on pairing_members for select using (in_pairing(pairing_id));
create policy invites_read on invites for select using (created_by = auth.uid());
create policy item_access_read on item_access for select using (user_id = auth.uid());
create policy person_links_read on person_links for select using (user_id = auth.uid());

-- Views for what other people may see (PV1, PV2). They run as their owner,
-- so their own WHERE clause is the whole check.
create view shared_entries as
  select e.id, e.item_id, e.user_id, e.track_id, e.op, e.amount, e.occurred_on,
         e.occurred_at, e.recorded_at, e.for_period, e.level, e.slot, e.voids,
         e.supersedes
  from entries e
  where e.visibility = 'shared' and can_read_item(e.item_id);

create view partner_items as
  select i.id, i.structure, i.name, i.colour, i.icon, i.timezone, i.mode,
         i.created_by, i.created_at, i.preset_id
  from items i
  where can_read_item(i.id);

-- Grants. Supabase's roles: anon (no session) and authenticated.
revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant select, insert, update on items to authenticated;
grant select, insert on item_versions, item_events, occurrence_overrides, entries
  to authenticated;
grant select, insert, update on pauses to authenticated;
grant select, insert, update, delete
  on settings, categories, tags, item_tags, reminders to authenticated;
grant select (id, display_name, created_at) on profiles to authenticated;
grant insert (id, display_name, push_token) on profiles to authenticated;
grant update (display_name, push_token) on profiles to authenticated;
grant select on item_members, pairings, pairing_members, invites, item_access,
  person_links to authenticated;
grant select on shared_entries, partner_items to authenticated;

grant execute on function
  can_read_item(uuid), can_write_item(uuid), in_pairing(uuid), purge_item(uuid),
  create_invite(uuid, text, jsonb), accept_invite(text, uuid),
  leave_pairing(uuid), leave_item(uuid)
  to authenticated;
grant execute on function invite_preview(text) to anon, authenticated;
