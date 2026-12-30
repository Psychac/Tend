-- v1.x: an invite to a Shared item says whether it is taken in turns
-- (domain spec SO3a), so the page can tell the invited person when they will
-- be reminded. As in 20261207000300, plus "turns".
--
-- Safe to run twice, and at any time: apps on older versions ignore it, and
-- until it is run the page says nothing about whose turn it is.
create or replace function invite_preview(p_token text)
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
    -- The newest start over all versions, as the app reads it. "first" is null
    -- once anyone does it again.
    'turns', coalesce((
      select v.extra->'turns'->>'first' is not null
      from item_versions v
      where v.item_id = i.id and v.extra->'turns'->>'at' is not null
      order by v.extra->'turns'->>'at' desc limit 1), false),
    'goal', (
      select p.goal from pairing_members pm join pairings p on p.id = pm.pairing_id
      where pm.item_id = i.id and pm.left_at is null limit 1)
  ) into v_result
  from items i where i.id = v_invite.item_id;

  return coalesce(v_result, jsonb_build_object('state', 'unknown'));
end $$;
