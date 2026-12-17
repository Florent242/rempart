-- ============================================================================
-- Rempart — migration 0009 : points de classement (au lieu de 1 point/victoire)
-- À exécuter APRÈS 0008_friday_arena.sql.
--
-- Chaque partie en ligne terminée attribue désormais des points de classement
-- (colonne `mode_rankings.points`) :
--   - victoire : `round(30 × facteur_mode × facteur_joueurs)` ;
--   - défaite / participation : 20 % de ce total ;
-- avec facteur_mode = classique 0.9, bullseye 1.0, bascule 1.1, parcours 1.2,
-- arène 1.4 et facteur_joueurs = 1 + 0.4 × (nombre_de_joueurs - 2).
-- Exemples : Classique à 2 = +27, Bascule à 4 = +59, Arène à 6 = +109.
--
-- Le barème Dart correspondant est dans `lib/core/ranking_points.dart`.
-- L'idempotence par (salle, numéro de match) reste inchangée et les lignes
-- existantes sont converties sans perte (1 ancienne victoire = 30 points,
-- ancienne participation = 5 points).
-- ============================================================================

alter table public.mode_rankings
  add column if not exists points integer not null default 0;

update public.mode_rankings
  set points = wins * 30 + greatest(games - wins, 0) * 5
  where points = 0 and (wins > 0 or games > 0);

drop index if exists public.mode_rankings_board_idx;

create index if not exists mode_rankings_points_board_idx
  on public.mode_rankings(mode, points desc, wins desc, games desc);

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
  v_players jsonb;
  v_player jsonb;
  v_user uuid;
  v_index integer;
  v_won boolean;
  v_name text;
  v_inserted integer;
  v_player_count integer;
  v_mode_factor numeric;
  v_players_factor numeric;
  v_win_points integer;
  v_loss_points integer;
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
  v_players := coalesce(v_room.state->'players', '[]'::jsonb);

  insert into public.ranked_matches(room_id, match_number, mode)
  values (p_room_id, v_match, v_mode)
  on conflict (room_id, match_number) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    return jsonb_build_object('recorded', false);
  end if;

  v_player_count := greatest(
    2,
    coalesce(
      nullif((v_room.state->'config'->>'playerCount')::integer, 0),
      jsonb_array_length(v_players),
      2
    )
  );
  v_mode_factor := case v_mode
    when 'classic' then 0.9
    when 'bullseye' then 1.0
    when 'beacon' then 1.1
    when 'run' then 1.2
    when 'arena' then 1.4
    else 1.0
  end;
  v_players_factor := 1 + 0.4 * (v_player_count - 2);
  v_win_points := round(30 * v_mode_factor * v_players_factor)::integer;
  v_loss_points := round(v_win_points * 0.2)::integer;

  for v_player in
    select value from jsonb_array_elements(v_players)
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
      user_id, mode, display_name, wins, games, points, updated_at
    )
    values (
      v_user,
      v_mode,
      v_name,
      case when v_won then 1 else 0 end,
      1,
      case when v_won then v_win_points else v_loss_points end,
      now()
    )
    on conflict (user_id, mode) do update
      set display_name = excluded.display_name,
          wins = public.mode_rankings.wins + excluded.wins,
          games = public.mode_rankings.games + excluded.games,
          points = public.mode_rankings.points + excluded.points,
          updated_at = now();
  end loop;

  return jsonb_build_object(
    'recorded', true,
    'mode', v_mode,
    'match_number', v_match,
    'win_points', v_win_points,
    'loss_points', v_loss_points
  );
end;
$$;

grant execute on function public.record_room_result(uuid) to authenticated;
