-- ============================================================================
-- Rempart — L'Arène du Vendredi
--
-- Chaque vendredi à 20h30 (heure de Paris) : 3 manches qualificatives puis
-- une Grande Finale. Assister est gratuit (spectateur, lecture seule) ;
-- participer consomme un Ticket du Vendredi (2 tickets gratuits par semaine et
-- par compte). Le champion de la semaine reçoit son badge et entre au
-- palmarès.
-- ============================================================================

-- Clé de semaine de l'Arène : date du vendredi de la semaine ISO courante
-- (lundi + 4 jours), calculée à l'heure de Paris.
create or replace function public.friday_arena_week_key()
returns date
language sql
stable
as $$
  select (
    date_trunc('week', (now() at time zone 'Europe/Paris'))::date + 4
  );
$$;

grant execute on function public.friday_arena_week_key() to authenticated;

-- Tickets du Vendredi (deux gratuits par semaine, consommés à l'entrée).
create table if not exists public.friday_tickets (
  user_id uuid not null references auth.users(id) on delete cascade,
  week_key date not null,
  tickets integer not null default 0 check (tickets >= 0),
  updated_at timestamptz not null default now(),
  primary key (user_id, week_key)
);

alter table public.friday_tickets enable row level security;

create policy "friday_tickets_select_own" on public.friday_tickets
  for select to authenticated using (auth.uid() = user_id);

revoke insert, update, delete on public.friday_tickets from authenticated;
grant select on public.friday_tickets to authenticated;

-- Participants inscrits à l'édition du vendredi.
create table if not exists public.friday_entries (
  week_key date not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default 'Joueur',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (week_key, user_id)
);

alter table public.friday_entries enable row level security;

create policy "friday_entries_select_all" on public.friday_entries
  for select to authenticated using (true);

revoke insert, update, delete on public.friday_entries from authenticated;
grant select on public.friday_entries to authenticated;

-- Palmarès : un champion par vendredi.
create table if not exists public.friday_champions (
  week_key date primary key,
  user_id uuid references auth.users(id) on delete set null,
  display_name text not null,
  crowned_at timestamptz not null default now()
);

alter table public.friday_champions enable row level security;

create policy "friday_champions_select_all" on public.friday_champions
  for select to authenticated using (true);

revoke insert, update, delete on public.friday_champions from authenticated;
grant select on public.friday_champions to authenticated;

-- ---------------------------------------------------------------------------
-- RPC : réclamer le ticket gratuit de la semaine (idempotent) et lire le solde
-- ---------------------------------------------------------------------------
create or replace function public.claim_friday_ticket()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_week date := public.friday_arena_week_key();
  v_tickets integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  insert into public.friday_tickets(user_id, week_key, tickets, updated_at)
  values (v_uid, v_week, 2, now())
  on conflict (user_id, week_key) do nothing;

  select tickets into v_tickets
  from public.friday_tickets
  where user_id = v_uid and week_key = v_week;

  return jsonb_build_object(
    'week_key', v_week,
    'tickets', coalesce(v_tickets, 0)
  );
end;
$$;

grant execute on function public.claim_friday_ticket() to authenticated;

-- ---------------------------------------------------------------------------
-- RPC : consommer un ticket pour participer (retourne entered=false si vide)
-- ---------------------------------------------------------------------------
create or replace function public.enter_friday_arena(p_name text default 'Joueur')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_week date := public.friday_arena_week_key();
  v_tickets integer;
  v_name text := coalesce(nullif(trim(p_name), ''), 'Joueur');
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  insert into public.friday_tickets(user_id, week_key, tickets, updated_at)
  values (v_uid, v_week, 0, now())
  on conflict (user_id, week_key) do nothing;

  update public.friday_tickets
  set tickets = tickets - 1,
      updated_at = now()
  where user_id = v_uid and week_key = v_week and tickets > 0
  returning tickets into v_tickets;

  if not found then
    select tickets into v_tickets
    from public.friday_tickets
    where user_id = v_uid and week_key = v_week;
    return jsonb_build_object(
      'entered', false,
      'tickets', coalesce(v_tickets, 0),
      'week_key', v_week
    );
  end if;

  insert into public.friday_entries(
    week_key, user_id, display_name, created_at, updated_at
  )
  values (v_week, v_uid, v_name, now(), now())
  on conflict (week_key, user_id) do update
    set display_name = excluded.display_name,
        updated_at = now();

  return jsonb_build_object(
    'entered', true,
    'tickets', v_tickets,
    'week_key', v_week
  );
end;
$$;

grant execute on function public.enter_friday_arena(text) to authenticated;

-- ---------------------------------------------------------------------------
-- RPC : couronner le champion du vendredi (premier couronnement conservé)
-- ---------------------------------------------------------------------------
create or replace function public.crown_friday_champion(
  p_week_key date,
  p_name text default 'Joueur'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_name text := coalesce(nullif(trim(p_name), ''), 'Joueur');
  v_champion public.friday_champions%rowtype;
  v_inserted integer;
  v_newly boolean := false;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  if p_week_key is null then
    p_week_key := public.friday_arena_week_key();
  end if;

  insert into public.friday_champions(week_key, user_id, display_name, crowned_at)
  values (p_week_key, v_uid, v_name, now())
  on conflict (week_key) do nothing;
  get diagnostics v_inserted = row_count;
  v_newly := v_inserted > 0;

  select * into v_champion
  from public.friday_champions
  where week_key = p_week_key;

  return jsonb_build_object(
    'crowned', v_newly,
    'week_key', v_champion.week_key,
    'user_id', v_champion.user_id,
    'display_name', v_champion.display_name,
    'crowned_at', v_champion.crowned_at
  );
end;
$$;

grant execute on function public.crown_friday_champion(date, text) to authenticated;
