-- ============================================================================
-- Blocade / Rempart — migration 0006 : matchmaking du mode Parcours
-- À exécuter APRÈS 0005_rankings.sql.
--
-- Le mode Parcours (run) demande une carte biscornue choisie avant la file
-- d'attente. `matchmake` accepte désormais `p_run_shape` (optionnel) et
-- n'apparie que les joueurs ayant choisi la même carte. Les autres modes
-- ignorent ce paramètre et gardent leur comportement inchangé.
-- ============================================================================

alter table public.matchmaking_queue
  add column if not exists run_shape text;

drop function if exists public.matchmake(text, integer, text);

create or replace function public.matchmake(
  p_mode text,
  p_max_players integer,
  p_name text,
  p_run_shape text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_run_shape text := case
    when p_mode = 'run' then coalesce(nullif(trim(p_run_shape), ''), 'bouteille')
    else null
  end;
  v_existing public.matchmaking_queue%rowtype;
  v_had_waiting boolean := false;
  v_count integer;
  v_rec record;
  v_players jsonb := '[]'::jsonb;
  v_settings jsonb;
  v_room jsonb;
  v_ids uuid[] := '{}';
  v_code text;
  v_display text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  if p_max_players < 2 or p_max_players > 6 then
    raise exception 'INVALID_PLAYER_COUNT';
  end if;

  perform pg_advisory_xact_lock(
    hashtext(
      'mm_' || p_mode || '_' || p_max_players::text || '_' ||
      coalesce(v_run_shape, '')
    )
  );

  -- Nettoyage des anciennes entrées appariées (> 1 minute).
  delete from public.matchmaking_queue
    where matched_at is not null and matched_at < now() - interval '1 minute';

  select * into v_existing from public.matchmaking_queue where user_id = v_uid;
  if found then
    if v_existing.room_id is not null then
      select code into v_display from public.rooms where id = v_existing.room_id;
      if found then
        return jsonb_build_object(
          'room_id', v_existing.room_id,
          'code', v_display
        );
      end if;
      -- La salle n'existe plus : on remet le joueur en file.
      delete from public.matchmaking_queue where user_id = v_uid;
    else
      v_had_waiting := true;
    end if;
  end if;

  if v_had_waiting
     and v_existing.mode = p_mode
     and v_existing.max_players = p_max_players
     and coalesce(v_existing.run_shape, '') = coalesce(v_run_shape, '') then
    update public.matchmaking_queue
      set display_name = coalesce(nullif(trim(p_name), ''), display_name),
          run_shape = v_run_shape
      where user_id = v_uid;
  else
    delete from public.matchmaking_queue where user_id = v_uid;
    insert into public.matchmaking_queue(
      user_id, display_name, mode, max_players, run_shape
    )
    values (
      v_uid,
      coalesce(nullif(trim(p_name), ''), 'Joueur'),
      p_mode,
      p_max_players,
      v_run_shape
    );
  end if;

  delete from public.matchmaking_queue
    where matched_at is null and created_at < now() - interval '2 minutes';

  select count(*) into v_count
    from public.matchmaking_queue
    where mode = p_mode
      and max_players = p_max_players
      and coalesce(run_shape, '') = coalesce(v_run_shape, '')
      and matched_at is null;

  if v_count >= p_max_players then
    for v_rec in
      select * from public.matchmaking_queue
      where mode = p_mode
        and max_players = p_max_players
        and coalesce(run_shape, '') = coalesce(v_run_shape, '')
        and matched_at is null
      order by created_at
      limit p_max_players
    loop
      v_players := v_players || jsonb_build_array(jsonb_build_object(
        'user_id', v_rec.user_id,
        'display_name', v_rec.display_name
      ));
      v_ids := array_append(v_ids, v_rec.user_id);
    end loop;

    v_settings := jsonb_build_object(
      'mode', p_mode,
      'maxPlayers', p_max_players,
      'seed', (random() * 1000000)::integer
    );
    if v_run_shape is not null then
      v_settings := v_settings || jsonb_build_object('runShape', v_run_shape);
    end if;
    v_room := public._create_room_with_players(v_ids[1], v_settings, v_players);
    update public.matchmaking_queue
      set room_id = (v_room->>'room_id')::uuid, matched_at = now()
      where user_id = any(v_ids);
    return v_room;
  end if;

  return null;
end;
$$;

grant execute on function public.matchmake(text, integer, text, text)
  to authenticated;
