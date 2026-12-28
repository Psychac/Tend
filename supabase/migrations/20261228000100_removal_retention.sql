-- The daily job that forgets removals older than 90 days (tech spec 9.4,
-- retention and reset; v0.2 step 13). The work is prune_sync_removals(),
-- from part 4; until now nothing called it.
--
-- It runs through pg_cron, which Supabase has. Where Postgres does not offer
-- pg_cron (these tests), nothing is scheduled and removals are kept: sync
-- still works, and the function can be called by any other scheduler. Where
-- pg_cron is offered, a failure here is an error, not a notice, so the job
-- cannot be missing without anyone knowing.
do $$
begin
  if exists (select from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
  end if;
  if to_regprocedure('cron.schedule(text, text, text)') is null then
    raise notice 'pg_cron is not available: old removals are not pruned';
    return;
  end if;

  -- 21:30 UTC is 03:00 in India. Scheduling the same name again replaces the
  -- job, so running this file twice leaves one. A missed day needs no
  -- catching up: the next run forgets everything past 90 days.
  perform cron.schedule('tend-prune-sync-removals', '30 21 * * *',
                        'select public.prune_sync_removals()');
end $$;
