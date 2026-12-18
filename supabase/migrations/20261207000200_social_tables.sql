-- Tend server schema, part 2: people, membership, pairings and invites.
-- Tech spec 4.2 and 5; domain spec 12 and 13.1.

-- One row per account. push_token is readable only by the server (see the
-- grants in 20261207000300_rules.sql): other people see id and display_name.
create table profiles (
  id           uuid primary key,  -- the auth user id
  display_name text not null,
  push_token   text,
  created_at   timestamptz not null default now()
);

-- Members of a Shared item (12.2). The creator has a 'creator' row once the
-- item is shared. Leaving sets left_at; rows are never deleted.
create table item_members (
  id        uuid primary key default gen_random_uuid(),
  item_id   uuid not null,
  user_id   uuid not null,
  role      text not null check (role in ('creator', 'member')),
  joined_at timestamptz not null default now(),
  left_at   timestamptz,
  unique (item_id, user_id)
);
create index item_members_user on item_members (user_id);

-- A Together link (12.3, SO7): it links people and a goal, not schedules.
-- style 'compete' is modelled but not offered in v1 (delivery section 3).
create table pairings (
  id         uuid primary key default gen_random_uuid(),
  style      text not null default 'collaborate'
             check (style in ('collaborate', 'compete')),
  goal       jsonb,
  round      jsonb,
  created_at timestamptz not null default now()
);

-- Each person's own copy in a pairing. Leaving sets left_at (SO10).
create table pairing_members (
  id         uuid primary key default gen_random_uuid(),
  pairing_id uuid not null,
  user_id    uuid not null,
  item_id    uuid not null,
  joined_at  timestamptz not null default now(),
  left_at    timestamptz,
  unique (pairing_id, user_id),
  unique (item_id)
);
create index pairing_members_user on pairing_members (user_id);

-- An invite works for 7 days and once (tech spec 9.4). The token is made by
-- the server (create_invite), never by the device, so it cannot be guessed.
create table invites (
  token      text primary key,
  kind       text not null check (kind in ('together', 'shared')),
  item_id    uuid not null,
  created_by uuid not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days',
  used_by    uuid,
  used_at    timestamptz
);
create index invites_item on invites (item_id);

-- Derived, kept by triggers, never written by a device: who may read which
-- item, and how. pull and the RLS policies both use it instead of joining
-- items, item_members and pairing_members, and a change to a person's row is
-- what grants or revokes (tech spec 9.4, TX80).
--
-- access:
-- * 'own'     the item's creator
-- * 'member'  an active member of a Shared item (reads and writes)
-- * 'partner' the other person in an active pairing (reads, never writes)
create table item_access (
  id      text primary key,  -- "<item_id>:<user_id>"
  item_id uuid not null,
  user_id uuid not null,
  access  text not null check (access in ('own', 'member', 'partner')),
  unique (item_id, user_id)
);
create index item_access_user on item_access (user_id);
