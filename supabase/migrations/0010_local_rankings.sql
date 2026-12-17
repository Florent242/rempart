-- ============================================================================
-- Rempart — migration 0010 : classements locaux (bots inclus)
-- À exécuter APRÈS 0009_rankings_points.sql.
--
-- Les parties locales (contre des bots ou en passé-plat) alimentent aussi le
-- classement par mode : le compte connecté et les bots rencontrés cumulent
-- leurs points avec les parties en ligne. Chaque bot reçoit la même identité
-- déterministe que dans `record_room_result`
-- (`md5('rempart-bot:' || lower(pseudo))`), ce qui permet à ses points de
-- s'additionner d'un mode de jeu à l'autre (local + matchmaking de secours).
--
-- L'appel est idempotent par (compte, client_id) : l'application conserve
-- les résultats hors-ligne en attente et les rejoue à la prochaine
-- connexion sans double comptage.
-- ============================================================================

create table if not exists public.ranked_local_matches (
  user_id uuid not null references auth.users(id) on delete cascade,
  client_id text not null,
  mode text not null,
  created_at timestamptz not null default now(),
  primary key (user_id, client_id)
);

alter table public.ranked_local_matches enable row level security;

revoke all on public.ranked_local_matches from authenticated, anon;

create or replace function public.record_local_result(
  p_client_id text,
  p_mode text,
  p_self_index integer,
  p_players jsonb,
  p_winners jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_mode text := nullif(trim(coalesce(p_mode, '')), '');
  v_client_id text := nullif(trim(coalesce(p_client_id, '')), '');
  v_players jsonb := coalesce(p_players, '[]'::jsonb);
  v_winners jsonb := coalesce(p_winners, '[]'::jsonb);
  v_player jsonb;
  v_user uuid;
  v_index integer;
  v_won boolean;
  v_name text;
  v_is_bot boolean;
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
  if v_client_id is null or length(v_client_id) > 160 then
    raise exception 'INVALID_CLIENT_ID';
  end if;
  if v_mode is null or v_mode not in (
    'classic', 'bullseye', 'beacon', 'run', 'arena'
  ) then
    raise exception 'INVALID_MODE';
  end if;
  if jsonb_typeof(v_players) <> 'array' then
    raise exception 'INVALID_PLAYERS';
  end if;
  if jsonb_typeof(v_winners) <> 'array' then
    raise exception 'INVALID_WINNERS';
  end if;

  v_player_count := jsonb_array_length(v_players);
  if v_player_count < 2 or v_player_count > 6 then
    raise exception 'INVALID_PLAYERS';
  end if;
  if p_self_index is null
     or p_self_index < 0
     or p_self_index >= v_player_count then
    raise exception 'INVALID_SELF';
  end if;

  insert into public.ranked_local_matches(user_id, client_id, mode)
  values (v_uid, v_client_id, v_mode)
  on conflict (user_id, client_id) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted = 0 then
    return jsonb_build_object('recorded', false);
  end if;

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
    if v_index < 0 or v_index >= v_player_count then
      continue;
    end if;
    v_name := coalesce(nullif(trim(v_player->>'name'), ''), 'Joueur');
    v_won := v_winners @> to_jsonb(v_index);
    v_is_bot := coalesce((v_player->>'isBot')::boolean, false);

    if v_index = p_self_index then
      v_user := v_uid;
    elsif v_is_bot then
      v_user := md5('rempart-bot:' || lower(v_name))::uuid;
    else
      -- Les autres humains d'un passé-plat local n'ont pas de compte
      -- identifiable côté serveur : seuls le compte appelant et les bots
      -- sont comptabilisés.
      continue;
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
    'players', v_player_count,
    'win_points', v_win_points,
    'loss_points', v_loss_points
  );
end;
$$;

revoke all on function public.record_local_result(
  text, text, integer, jsonb, jsonb
) from public;
grant execute on function public.record_local_result(
  text, text, integer, jsonb, jsonb
) to authenticated;
