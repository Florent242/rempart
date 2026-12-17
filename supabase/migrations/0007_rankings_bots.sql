-- ============================================================================
-- Rempart — Classements : les bots de secours comptent aussi
--
-- La migration 0005 ignorait les joueurs sans `userId` (bots de secours). Or
-- une partie en ligne contre des bots doit pouvoir placer le bot vainqueur au
-- classement du mode (ex. : top Classique).
--
-- Chaque bot reçoit une identité stable dérivée de son pseudo (UUID
-- déterministe `md5('rempart-bot:' || pseudo)`), ce qui permet de cumuler ses
-- victoires d'une partie à l'autre sans modifier le schéma de `mode_rankings`.
-- L'idempotence par (salle, numéro de match) est conservée telle quelle.
-- ============================================================================

-- Les bots n'ont pas de compte `auth.users` : on retire la clé étrangère pour
-- que leur identité déterministe puisse être référencée dans le classement.
-- Les joueurs réels conservent leur identité `auth.users` et leur suppression
-- est gérée par l'application (RPC security definer).
alter table public.mode_rankings
  drop constraint if exists mode_rankings_user_id_fkey;

create or replace function public.record_room_result(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_mode text;
  v_match integer;
  v_winners jsonb;
  v_player jsonb;
  v_user uuid;
  v_index integer;
  v_won boolean;
  v_name text;
  v_inserted integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  select * into v_room from public.rooms where id = p_room_id for update;
  if not found then
    raise exception 'ROOM_NOT_FOUND';
  end if;
  if v_room.host_id <> v_uid then
    raise exception 'NOT_HOST';
  end if;
  if v_room.state is null
     or coalesce(v_room.state->>'status', '') <> 'finished' then
    return jsonb_build_object('recorded', false);
  end if;

  v_mode := coalesce(
    nullif(v_room.state->'config'->>'mode', ''),
    nullif(v_room.settings->>'mode', ''),
    'bullseye'
  );
  v_match := coalesce((v_room.state->>'matchNumber')::integer, 1);
  v_winners := coalesce(v_room.state->'winners', '[]'::jsonb);

  insert into public.ranked_matches(room_id, match_number, mode)
  values (p_room_id, v_match, v_mode)
  on conflict (room_id, match_number) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    return jsonb_build_object('recorded', false);
  end if;

  for v_player in
    select value
    from jsonb_array_elements(
      coalesce(v_room.state->'players', '[]'::jsonb)
    )
  loop
    v_index := coalesce((v_player->>'index')::integer, -1);
    v_won := v_winners @> to_jsonb(v_index);
    v_name := coalesce(nullif(trim(v_player->>'name'), ''), 'Joueur');

    -- Joueur avec compte : identité réelle. Bot (ou identifiant vide) :
    -- identité stable dérivée du pseudo pour figurer au classement.
    if coalesce(v_player->>'userId', '') = '' then
      v_user := md5('rempart-bot:' || lower(v_name))::uuid;
    else
      begin
        v_user := (v_player->>'userId')::uuid;
      exception when invalid_text_representation then
        v_user := md5('rempart-bot:' || lower(v_name))::uuid;
      end;
    end if;

    insert into public.mode_rankings(
      user_id, mode, display_name, wins, games, updated_at
    )
    values (
      v_user,
      v_mode,
      v_name,
      case when v_won then 1 else 0 end,
      1,
      now()
    )
    on conflict (user_id, mode) do update
      set display_name = excluded.display_name,
          wins = public.mode_rankings.wins + excluded.wins,
          games = public.mode_rankings.games + excluded.games,
          updated_at = now();
  end loop;

  return jsonb_build_object(
    'recorded', true,
    'mode', v_mode,
    'match_number', v_match
  );
end;
$$;

grant execute on function public.record_room_result(uuid) to authenticated;
