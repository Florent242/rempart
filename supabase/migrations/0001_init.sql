-- ============================================================================
-- Blocade — schéma Supabase complet
-- (profils, salles multijoueur, matchmaking, tournois Royale, Realtime)
-- À exécuter dans Supabase : SQL Editor ou `supabase db push`.
-- ============================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. Profils
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Joueur',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles_select_all" on public.profiles
  for select to authenticated using (true);
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated with check (auth.uid() = id);
create policy "profiles_update_own" on public.profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles(id, display_name)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'display_name', ''), 'Joueur'))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- 2. Salles de jeu
-- ---------------------------------------------------------------------------
create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  host_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'lobby' check (status in ('lobby', 'playing', 'finished')),
  settings jsonb not null default '{}'::jsonb,
  state jsonb,
  version integer not null default 1,
  tournament_match_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists rooms_code_idx on public.rooms(code);
create index if not exists rooms_host_idx on public.rooms(host_id);

create table if not exists public.room_players (
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  seat integer not null,
  display_name text not null default 'Joueur',
  joined_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

create index if not exists room_players_room_idx on public.room_players(room_id);

alter table public.rooms enable row level security;
alter table public.room_players enable row level security;

create policy "rooms_select_all" on public.rooms
  for select to authenticated using (true);
create policy "rooms_update_host" on public.rooms
  for update to authenticated using (auth.uid() = host_id) with check (auth.uid() = host_id);
create policy "rooms_delete_host" on public.rooms
  for delete to authenticated using (auth.uid() = host_id);

create policy "room_players_select_all" on public.room_players
  for select to authenticated using (true);

-- ---------------------------------------------------------------------------
-- 3. File de matchmaking
-- ---------------------------------------------------------------------------
create table if not exists public.matchmaking_queue (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Joueur',
  mode text not null,
  max_players integer not null,
  room_id uuid references public.rooms(id) on delete set null,
  created_at timestamptz not null default now(),
  matched_at timestamptz
);

alter table public.matchmaking_queue enable row level security;

create policy "queue_select_own" on public.matchmaking_queue
  for select to authenticated using (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- 4. Tournois Royale (élimination directe : 2, 4 ou 8 joueurs)
-- ---------------------------------------------------------------------------
create table if not exists public.tournaments (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  max_players integer not null default 8 check (max_players in (2, 4, 8)),
  status text not null default 'lobby' check (status in ('lobby', 'running', 'finished')),
  created_at timestamptz not null default now()
);

create table if not exists public.tournament_entries (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default 'Joueur',
  seed integer not null,
  joined_at timestamptz not null default now(),
  primary key (tournament_id, user_id)
);

create table if not exists public.tournament_matches (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  round integer not null,
  slot integer not null,
  player1_id uuid references auth.users(id) on delete set null,
  player2_id uuid references auth.users(id) on delete set null,
  winner_id uuid references auth.users(id) on delete set null,
  room_id uuid references public.rooms(id) on delete set null,
  status text not null default 'pending' check (status in ('pending', 'ready', 'playing', 'finished')),
  created_at timestamptz not null default now(),
  unique (tournament_id, round, slot)
);

alter table public.tournaments enable row level security;
alter table public.tournament_entries enable row level security;
alter table public.tournament_matches enable row level security;

create policy "tournaments_select_all" on public.tournaments
  for select to authenticated using (true);
create policy "tournament_entries_select_all" on public.tournament_entries
  for select to authenticated using (true);
create policy "tournament_matches_select_all" on public.tournament_matches
  for select to authenticated using (true);

-- ---------------------------------------------------------------------------
-- 5. Fonctions internes
-- ---------------------------------------------------------------------------
create or replace function public._create_room_with_players(
  p_host uuid,
  p_settings jsonb,
  p_players jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
  v_id uuid;
  v_i integer := 0;
  v_p jsonb;
begin
  loop
    v_code := upper(substr(md5(random()::text || clock_timestamp()::text || gen_random_uuid()::text), 1, 6));
    exit when not exists (select 1 from public.rooms where code = v_code);
  end loop;

  insert into public.rooms(code, host_id, settings, status)
  values (v_code, p_host, coalesce(p_settings, '{}'::jsonb), 'lobby')
  returning id into v_id;

  for v_p in select value from jsonb_array_elements(p_players) loop
    insert into public.room_players(room_id, user_id, seat, display_name)
    values (
      v_id,
      (v_p->>'user_id')::uuid,
      v_i,
      coalesce(nullif(trim(v_p->>'display_name'), ''), 'Joueur')
    );
    v_i := v_i + 1;
  end loop;

  return jsonb_build_object('room_id', v_id, 'code', v_code);
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. RPC salles
-- ---------------------------------------------------------------------------
create or replace function public.create_room(p_settings jsonb, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  return public._create_room_with_players(
    v_uid,
    coalesce(p_settings, '{}'::jsonb),
    jsonb_build_array(jsonb_build_object(
      'user_id', v_uid,
      'display_name', coalesce(nullif(trim(p_name), ''), 'Joueur')
    ))
  );
end;
$$;

create or replace function public.join_room(p_code text, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_count integer;
  v_seat integer;
  v_max integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  if p_code is null or length(trim(p_code)) = 0 then
    raise exception 'ROOM_NOT_FOUND';
  end if;
  select * into v_room from public.rooms
    where code = upper(trim(p_code)) for update;
  if not found then
    raise exception 'ROOM_NOT_FOUND';
  end if;
  if exists (
    select 1 from public.room_players
    where room_id = v_room.id and user_id = v_uid
  ) then
    return jsonb_build_object('room_id', v_room.id, 'code', v_room.code);
  end if;
  if v_room.status <> 'lobby' then
    raise exception 'ROOM_ALREADY_STARTED';
  end if;
  select count(*) into v_count from public.room_players where room_id = v_room.id;
  v_max := coalesce((v_room.settings->>'maxPlayers')::integer, 6);
  if v_count >= v_max then
    raise exception 'ROOM_FULL';
  end if;
  select coalesce(max(seat) + 1, 0) into v_seat
    from public.room_players where room_id = v_room.id;
  insert into public.room_players(room_id, user_id, seat, display_name)
  values (v_room.id, v_uid, v_seat, coalesce(nullif(trim(p_name), ''), 'Joueur'));
  return jsonb_build_object('room_id', v_room.id, 'code', v_room.code);
end;
$$;

create or replace function public.leave_room(p_room_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_next uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  select * into v_room from public.rooms where id = p_room_id for update;
  if not found then
    return;
  end if;
  -- On ne quitte que les salles en attente (pas une partie en cours).
  if v_room.status <> 'lobby' then
    return;
  end if;
  delete from public.room_players where room_id = p_room_id and user_id = v_uid;
  if v_room.host_id = v_uid then
    select user_id into v_next
      from public.room_players
      where room_id = p_room_id
      order by seat limit 1;
    if v_next is null then
      delete from public.rooms where id = p_room_id;
    else
      update public.rooms set host_id = v_next, updated_at = now() where id = p_room_id;
    end if;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. RPC matchmaking rapide
-- ---------------------------------------------------------------------------
create or replace function public.matchmake(
  p_mode text,
  p_max_players integer,
  p_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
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

  perform pg_advisory_xact_lock(hashtext('mm_' || p_mode || '_' || p_max_players::text));

  -- Nettoyage des anciennes entrées appariées (> 1 minute).
  delete from public.matchmaking_queue
    where matched_at is not null and matched_at < now() - interval '1 minute';

  select * into v_existing from public.matchmaking_queue where user_id = v_uid;
  if found then
    if v_existing.room_id is not null then
      select code into v_display from public.rooms where id = v_existing.room_id;
      if found then
        return jsonb_build_object('room_id', v_existing.room_id, 'code', v_display);
      end if;
      -- La salle n'existe plus : on remet le joueur en file.
      delete from public.matchmaking_queue where user_id = v_uid;
      v_existing := null;
    else
      v_had_waiting := true;
    end if;
  end if;

  if v_had_waiting and v_existing.mode = p_mode and v_existing.max_players = p_max_players then
    update public.matchmaking_queue
      set display_name = coalesce(nullif(trim(p_name), ''), display_name)
      where user_id = v_uid;
  else
    delete from public.matchmaking_queue where user_id = v_uid;
    insert into public.matchmaking_queue(user_id, display_name, mode, max_players)
    values (v_uid, coalesce(nullif(trim(p_name), ''), 'Joueur'), p_mode, p_max_players);
  end if;

  delete from public.matchmaking_queue
    where matched_at is null and created_at < now() - interval '2 minutes';

  select count(*) into v_count
    from public.matchmaking_queue
    where mode = p_mode and max_players = p_max_players and matched_at is null;

  if v_count >= p_max_players then
    for v_rec in
      select * from public.matchmaking_queue
      where mode = p_mode and max_players = p_max_players and matched_at is null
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
    v_room := public._create_room_with_players(v_ids[1], v_settings, v_players);
    update public.matchmaking_queue
      set room_id = (v_room->>'room_id')::uuid, matched_at = now()
      where user_id = any(v_ids);
    return v_room;
  end if;

  return null;
end;
$$;

create or replace function public.cancel_queue()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  delete from public.matchmaking_queue where user_id = auth.uid() and matched_at is null;
end;
$$;

-- ---------------------------------------------------------------------------
-- 8. RPC tournois Royale
-- ---------------------------------------------------------------------------
create or replace function public.get_daily_tournament(p_max_players integer default 8)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_t public.tournaments%rowtype;
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  if p_max_players not in (2, 4, 8) then
    raise exception 'INVALID_TOURNAMENT_SIZE';
  end if;

  perform pg_advisory_xact_lock(hashtext('tournament_lobby_' || p_max_players::text));

  select t.* into v_t
    from public.tournaments t
    where t.status = 'lobby'
      and t.max_players = p_max_players
      and (select count(*) from public.tournament_entries e where e.tournament_id = t.id) < t.max_players
    order by t.created_at
    limit 1;

  if not found then
    insert into public.tournaments(name, max_players)
    values ('Royale du jour', p_max_players)
    returning * into v_t;
  end if;
  return to_jsonb(v_t);
end;
$$;

create or replace function public.join_tournament(p_tournament_id uuid, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_t public.tournaments%rowtype;
  v_count integer;
  v_slot integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  select * into v_t from public.tournaments where id = p_tournament_id for update;
  if not found then
    raise exception 'TOURNAMENT_NOT_FOUND';
  end if;
  if exists (
    select 1 from public.tournament_entries
    where tournament_id = p_tournament_id and user_id = v_uid
  ) then
    return to_jsonb(v_t);
  end if;
  if v_t.status <> 'lobby' then
    raise exception 'TOURNAMENT_ALREADY_STARTED';
  end if;
  select count(*) into v_count
    from public.tournament_entries where tournament_id = p_tournament_id;
  if v_count >= v_t.max_players then
    raise exception 'TOURNAMENT_FULL';
  end if;

  insert into public.tournament_entries(tournament_id, user_id, display_name, seed)
  values (
    p_tournament_id,
    v_uid,
    coalesce(nullif(trim(p_name), ''), 'Joueur'),
    v_count + 1
  );
  v_count := v_count + 1;

  if v_count = v_t.max_players then
    for v_slot in 0..((v_t.max_players / 2) - 1) loop
      insert into public.tournament_matches(tournament_id, round, slot, player1_id, player2_id, status)
      values (
        p_tournament_id,
        1,
        v_slot,
        (select user_id from public.tournament_entries
          where tournament_id = p_tournament_id and seed = v_slot * 2 + 1),
        (select user_id from public.tournament_entries
          where tournament_id = p_tournament_id and seed = v_slot * 2 + 2),
        'pending'
      );
    end loop;
    update public.tournaments set status = 'running' where id = p_tournament_id;
    v_t.status := 'running';
  end if;

  return to_jsonb(v_t);
end;
$$;

create or replace function public.open_tournament_match(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_m public.tournament_matches%rowtype;
  v_p1name text;
  v_p2name text;
  v_settings jsonb;
  v_room jsonb;
  v_code text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  select * into v_m from public.tournament_matches where id = p_match_id for update;
  if not found then
    raise exception 'MATCH_NOT_FOUND';
  end if;
  if v_uid <> v_m.player1_id and v_uid <> v_m.player2_id then
    raise exception 'NOT_IN_MATCH';
  end if;
  if v_m.status = 'finished' then
    raise exception 'MATCH_FINISHED';
  end if;
  if v_m.room_id is not null then
    select code into v_code from public.rooms where id = v_m.room_id;
    return jsonb_build_object('room_id', v_m.room_id, 'code', v_code);
  end if;

  select display_name into v_p1name from public.tournament_entries
    where tournament_id = v_m.tournament_id and user_id = v_m.player1_id;
  select display_name into v_p2name from public.tournament_entries
    where tournament_id = v_m.tournament_id and user_id = v_m.player2_id;

  v_settings := jsonb_build_object(
    'mode', 'bullseye',
    'maxPlayers', 2,
    'seed', (random() * 1000000)::integer,
    'tournamentMatchId', v_m.id,
    'tournament', true
  );
  v_room := public._create_room_with_players(
    v_m.player1_id,
    v_settings,
    jsonb_build_array(
      jsonb_build_object('user_id', v_m.player1_id, 'display_name', coalesce(v_p1name, 'Joueur 1')),
      jsonb_build_object('user_id', v_m.player2_id, 'display_name', coalesce(v_p2name, 'Joueur 2'))
    )
  );
  update public.tournament_matches
    set room_id = (v_room->>'room_id')::uuid, status = 'ready'
    where id = v_m.id;
  return v_room;
end;
$$;

create or replace function public.report_tournament_winner(p_match_id uuid, p_winner_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_m public.tournament_matches%rowtype;
  v_t public.tournaments%rowtype;
  v_room public.rooms%rowtype;
  v_round_count integer;
  v_finished integer;
  v_total_rounds integer;
  v_slot integer;
  v_w1 uuid;
  v_w2 uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  select * into v_m from public.tournament_matches where id = p_match_id for update;
  if not found then
    raise exception 'MATCH_NOT_FOUND';
  end if;
  if p_winner_id is distinct from v_m.player1_id and p_winner_id is distinct from v_m.player2_id then
    raise exception 'INVALID_WINNER';
  end if;
  if v_m.room_id is not null then
    select * into v_room from public.rooms where id = v_m.room_id;
    if not found or v_room.host_id <> v_uid then
      raise exception 'ONLY_HOST_CAN_REPORT';
    end if;
  end if;
  if v_m.status = 'finished' then
    return jsonb_build_object('ok', true);
  end if;

  update public.tournament_matches
    set winner_id = p_winner_id, status = 'finished'
    where id = v_m.id;

  select * into v_t from public.tournaments where id = v_m.tournament_id for update;
  select count(*) into v_finished
    from public.tournament_matches
    where tournament_id = v_t.id and round = v_m.round and status = 'finished';
  v_round_count := v_t.max_players / (power(2, v_m.round)::integer);

  if v_finished >= v_round_count then
    v_total_rounds := round(ln(v_t.max_players) / ln(2));
    if v_m.round >= v_total_rounds then
      update public.tournaments set status = 'finished' where id = v_t.id;
    else
      for v_slot in 0..((v_round_count / 2) - 1) loop
        select winner_id into v_w1 from public.tournament_matches
          where tournament_id = v_t.id and round = v_m.round and slot = v_slot * 2;
        select winner_id into v_w2 from public.tournament_matches
          where tournament_id = v_t.id and round = v_m.round and slot = v_slot * 2 + 1;
        insert into public.tournament_matches(tournament_id, round, slot, player1_id, player2_id, status)
        values (v_t.id, v_m.round + 1, v_slot, v_w1, v_w2, 'pending')
        on conflict (tournament_id, round, slot) do nothing;
      end loop;
    end if;
  end if;

  return jsonb_build_object('ok', true);
end;
$$;

-- ---------------------------------------------------------------------------
-- 9. Droits d'exécution
-- ---------------------------------------------------------------------------
grant execute on function public.create_room(jsonb, text) to authenticated;
grant execute on function public.join_room(text, text) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;
grant execute on function public.matchmake(text, integer, text) to authenticated;
grant execute on function public.cancel_queue() to authenticated;
grant execute on function public.get_daily_tournament(integer) to authenticated;
grant execute on function public.join_tournament(uuid, text) to authenticated;
grant execute on function public.open_tournament_match(uuid) to authenticated;
grant execute on function public.report_tournament_winner(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 10. Realtime (diffusion des changements de salles / lobby / tournois)
-- ---------------------------------------------------------------------------
alter publication supabase_realtime add table public.rooms;
alter publication supabase_realtime add table public.room_players;
alter publication supabase_realtime add table public.tournaments;
alter publication supabase_realtime add table public.tournament_entries;
alter publication supabase_realtime add table public.tournament_matches;
