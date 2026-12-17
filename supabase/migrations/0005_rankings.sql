-- ============================================================================
-- Blocade / Rempart — migration 0005 : classements en ligne par mode
-- À exécuter APRÈS 0004_abandon.sql.
--
-- Chaque partie en ligne terminée est enregistrée par l'hôte via la RPC
-- `record_room_result`. Le résultat est dérivé de `rooms.state` (joueurs et
-- vainqueurs) et comptabilisé une seule fois par salle et numéro de match
-- (les revanches comptent donc comme de nouveaux matchs). Les parties
-- complétées automatiquement par des adversaires de secours sont incluses :
-- le joueur humain de la salle voit sa partie comptée, les adversaires sans
-- compte utilisateur étant simplement ignorés.
-- ============================================================================

create table if not exists public.mode_rankings (
  user_id uuid not null references auth.users(id) on delete cascade,
  mode text not null,
  display_name text not null default 'Joueur',
  wins integer not null default 0,
  games integer not null default 0,
  updated_at timestamptz not null default now(),
  primary key (user_id, mode)
);

create index if not exists mode_rankings_board_idx
  on public.mode_rankings(mode, wins desc, games desc);

alter table public.mode_rankings enable row level security;

create policy "mode_rankings_select_all" on public.mode_rankings
  for select to authenticated using (true);

-- Les écritures passent uniquement par la RPC security definer ci-dessous.
revoke insert, update, delete on public.mode_rankings from authenticated;
grant select on public.mode_rankings to authenticated;

-- Journal des matchs déjà comptabilisés (idempotence salle + n° de match).
create table if not exists public.ranked_matches (
  room_id uuid not null references public.rooms(id) on delete cascade,
  match_number integer not null,
  mode text not null,
  created_at timestamptz not null default now(),
  primary key (room_id, match_number)
);

alter table public.ranked_matches enable row level security;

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
    if coalesce(v_player->>'userId', '') = '' then
      continue;
    end if;
    v_user := (v_player->>'userId')::uuid;
    v_index := coalesce((v_player->>'index')::integer, -1);
    v_won := v_winners @> to_jsonb(v_index);
    v_name := coalesce(nullif(trim(v_player->>'name'), ''), 'Joueur');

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
