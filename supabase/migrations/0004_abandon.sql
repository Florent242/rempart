-- ============================================================================
-- Blocade — migration 0004 : abandon propre d'une salle / partie en ligne
-- À exécuter APRÈS 0003_room_invites.sql.
--
-- `abandon_room` couvre tous les états :
--   - salon en attente : retire le joueur (transfère l'hôte ou supprime) ;
--   - partie en cours : marque le joueur forfait, termine la salle et
--     déclare vainqueurs les joueurs encore actifs (filet de sécurité si
--     l'hôte n'est pas là pour traiter le forfait en Realtime) ;
--   - partie terminée : retire simplement le joueur pour qu'elle ne
--     réapparaisse pas dans « Reprendre ».
-- ============================================================================

create or replace function public.abandon_room(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_next uuid;
  v_state jsonb;
  v_players jsonb;
  v_new_players jsonb := '[]'::jsonb;
  v_item jsonb;
  v_winners jsonb := '[]'::jsonb;
  v_idx integer := 0;
  v_player_uid text;
  v_eliminated boolean;
  v_name text;
  v_leaver_name text := 'Un joueur';
  v_version integer;
  v_leaver_was_eliminated boolean := false;
  v_active_after integer := 0;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  select * into v_room from public.rooms where id = p_room_id for update;
  if not found then
    raise exception 'ROOM_NOT_FOUND';
  end if;
  if not exists (
    select 1 from public.room_players
    where room_id = p_room_id and user_id = v_uid
  ) then
    raise exception 'NOT_IN_ROOM';
  end if;

  -- Salon en attente : même logique que leave_room.
  if v_room.status = 'lobby' then
    delete from public.room_players
      where room_id = p_room_id and user_id = v_uid;
    if v_room.host_id = v_uid then
      select user_id into v_next
        from public.room_players
        where room_id = p_room_id
        order by seat limit 1;
      if v_next is null then
        delete from public.rooms where id = p_room_id;
      else
        update public.rooms
          set host_id = v_next, updated_at = now()
          where id = p_room_id;
      end if;
    end if;
    return jsonb_build_object('status', 'lobby', 'left', true);
  end if;

  -- Partie déjà terminée : simple retrait de la liste.
  if v_room.status = 'finished' then
    delete from public.room_players
      where room_id = p_room_id and user_id = v_uid;
    return jsonb_build_object('status', 'finished');
  end if;

  -- Partie en cours : forfait + clôture.
  v_state := coalesce(v_room.state, '{}'::jsonb);
  v_players := coalesce(v_state->'players', '[]'::jsonb);

  select coalesce(nullif(trim(display_name), ''), 'Joueur') into v_leaver_name
    from public.room_players
    where room_id = p_room_id and user_id = v_uid;

  if jsonb_typeof(v_players) = 'array' then
    for v_item in select value from jsonb_array_elements(v_players) loop
      v_player_uid := v_item->>'userId';
      v_name := coalesce(nullif(trim(v_item->>'name'), ''), 'Joueur');
      v_eliminated := coalesce((v_item->>'eliminated')::boolean, false);
      if v_player_uid = v_uid::text then
        v_leaver_was_eliminated := v_eliminated;
        v_item := jsonb_set(v_item, '{eliminated}', 'true'::jsonb);
        v_eliminated := true;
        v_leaver_name := v_name;
      elsif not v_eliminated then
        v_winners := v_winners || to_jsonb(v_idx);
        v_active_after := v_active_after + 1;
      end if;
      v_new_players := v_new_players || jsonb_build_array(v_item);
      v_idx := v_idx + 1;
    end loop;
    v_state := jsonb_set(v_state, '{players}', v_new_players);
  end if;

  -- L'hôte a déjà traité le forfait en Realtime et la partie continue à
  -- plusieurs : on retire simplement le joueur de la salle.
  if v_leaver_was_eliminated and v_active_after >= 2 then
    delete from public.room_players
      where room_id = p_room_id and user_id = v_uid;
    return jsonb_build_object('status', 'playing', 'left', true);
  end if;

  v_version := coalesce((v_state->>'version')::integer, v_room.version) + 1;
  v_state := jsonb_set(v_state, '{status}', '"finished"'::jsonb);
  v_state := jsonb_set(v_state, '{winners}', v_winners);
  v_state := jsonb_set(
    v_state,
    '{message}',
    to_jsonb(v_leaver_name || ' a abandonné la partie.')
  );
  v_state := jsonb_set(v_state, '{version}', to_jsonb(v_version));

  update public.rooms
    set status = 'finished',
        state = v_state,
        version = v_version,
        updated_at = now()
    where id = p_room_id;

  delete from public.room_players
    where room_id = p_room_id and user_id = v_uid;

  return jsonb_build_object(
    'status', 'finished',
    'winners', v_winners,
    'version', v_version
  );
end;
$$;

grant execute on function public.abandon_room(uuid) to authenticated;
