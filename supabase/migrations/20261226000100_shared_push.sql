-- v0.3 step 5: a shared entry on a Shared item wakes its other members
-- (12.2, TX45), so another member's done clears their reminder (RM2): the
-- push starts a sync, and the sync plans reminders again. As before, a
-- Together copy wakes the other people in its pairing. Never the writer, nor
-- anyone who left; queue_push sends each person at most one push per
-- transaction.
create or replace function entries_push() returns trigger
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
    union
    select m.user_id
    from item_members m
    where m.item_id = new.item_id
      and m.user_id <> new.user_id
      and m.left_at is null
  loop
    perform queue_push(r.user_id);
  end loop;
  return null;
end $$;
