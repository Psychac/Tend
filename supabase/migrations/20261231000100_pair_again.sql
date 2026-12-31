-- v1.x: once a pair ends, or an unanswered invite is stopped, either copy can
-- be used for Together again (domain spec SO10). The first version allowed one
-- row per item for good, ended ones included; now one that has not ended.
--
-- Safe to run twice, and at any time: no row changes, and every copy has at
-- most one row now, so the new rule holds already.
create unique index if not exists pairing_members_one_active
  on pairing_members (item_id) where left_at is null;
alter table pairing_members
  drop constraint if exists pairing_members_item_id_key;
