-- ============================================================================
-- Blocade — migration 0002 : code ami + système d'amis
-- À exécuter APRÈS 0001_init.sql.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Code ami unique sur chaque profil (6 caractères partageables)
-- ---------------------------------------------------------------------------
alter table public.profiles add column if not exists friend_code text;

create or replace function public._generate_friend_code()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
begin
  loop
    v_code := upper(substr(
      md5(random()::text || clock_timestamp()::text || gen_random_uuid()::text),
      1, 6
    ));
    exit when not exists (
      select 1 from public.profiles where upper(friend_code) = v_code
    );
  end loop;
  return v_code;
end;
$$;

create or replace function public.profiles_set_friend_code()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.friend_code is null or length(trim(new.friend_code)) = 0 then
    new.friend_code := public._generate_friend_code();
  end if;
  new.friend_code := upper(new.friend_code);
  return new;
end;
$$;

drop trigger if exists profiles_before_insert_friend_code on public.profiles;
create trigger profiles_before_insert_friend_code
  before insert on public.profiles
  for each row execute function public.profiles_set_friend_code();

-- Met à jour le trigger de création d'utilisateur pour inclure le code ami.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles(id, display_name, friend_code)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'display_name', ''), 'Joueur'),
    public._generate_friend_code()
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Renseigne le code ami des profils existants.
do $$
declare
  r record;
begin
  for r in select id from public.profiles where friend_code is null loop
    update public.profiles
      set friend_code = public._generate_friend_code()
      where id = r.id;
  end loop;
end;
$$;

update public.profiles set friend_code = upper(friend_code) where friend_code is not null;
alter table public.profiles alter column friend_code set not null;

create unique index if not exists profiles_friend_code_unique
  on public.profiles (upper(friend_code));

-- ---------------------------------------------------------------------------
-- 2. Table des amitiés
-- ---------------------------------------------------------------------------
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (requester_id <> addressee_id)
);

create unique index if not exists friendships_pair_unique
  on public.friendships (
    least(requester_id, addressee_id),
    greatest(requester_id, addressee_id)
  );
create index if not exists friendships_requester_idx on public.friendships(requester_id);
create index if not exists friendships_addressee_idx on public.friendships(addressee_id);

alter table public.friendships enable row level security;

drop policy if exists "friendships_select_own" on public.friendships;
create policy "friendships_select_own" on public.friendships
  for select to authenticated
  using (auth.uid() = requester_id or auth.uid() = addressee_id);

grant select on public.friendships to authenticated;

-- ---------------------------------------------------------------------------
-- 3. RPC amis
-- ---------------------------------------------------------------------------
create or replace function public.send_friend_request(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_target uuid;
  v_existing public.friendships%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  if p_code is null or length(trim(p_code)) = 0 then
    raise exception 'FRIEND_NOT_FOUND';
  end if;

  select id into v_target
    from public.profiles
    where upper(friend_code) = upper(trim(p_code))
    limit 1;
  if v_target is null then
    raise exception 'FRIEND_NOT_FOUND';
  end if;
  if v_target = v_uid then
    raise exception 'CANNOT_ADD_SELF';
  end if;

  select * into v_existing
    from public.friendships
    where (requester_id = v_uid and addressee_id = v_target)
       or (requester_id = v_target and addressee_id = v_uid)
    for update;

  if found then
    if v_existing.status = 'accepted' then
      raise exception 'ALREADY_FRIENDS';
    end if;
    if v_existing.addressee_id = v_uid then
      -- Demande reçue : on l'accepte directement.
      update public.friendships
        set status = 'accepted', updated_at = now()
        where id = v_existing.id;
      return jsonb_build_object('status', 'accepted');
    end if;
    raise exception 'REQUEST_PENDING';
  end if;

  insert into public.friendships(requester_id, addressee_id, status)
  values (v_uid, v_target, 'pending');
  return jsonb_build_object('status', 'pending');
end;
$$;

create or replace function public.respond_friend_request(
  p_friendship_id uuid,
  p_accept boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_f public.friendships%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  select * into v_f from public.friendships
    where id = p_friendship_id for update;
  if not found then
    raise exception 'REQUEST_NOT_FOUND';
  end if;
  if v_f.addressee_id <> v_uid then
    raise exception 'NOT_ADDRESSEE';
  end if;
  if v_f.status <> 'pending' then
    return;
  end if;
  if p_accept then
    update public.friendships
      set status = 'accepted', updated_at = now()
      where id = p_friendship_id;
  else
    delete from public.friendships where id = p_friendship_id;
  end if;
end;
$$;

create or replace function public.remove_friend(p_friend_id uuid)
returns void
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
  delete from public.friendships
    where (requester_id = v_uid and addressee_id = p_friend_id)
       or (requester_id = p_friend_id and addressee_id = v_uid);
end;
$$;

grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Realtime : les demandes d'amis arrivent en direct
-- ---------------------------------------------------------------------------
alter publication supabase_realtime add table public.friendships;
