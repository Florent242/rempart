-- ============================================================================
-- Blocade — migration 0003 : invitations de salon entre amis
-- À exécuter APRÈS 0002_friends.sql.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Table des invitations
-- ---------------------------------------------------------------------------
create table if not exists public.room_invites (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  inviter_id uuid not null references public.profiles(id) on delete cascade,
  invitee_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (room_id, invitee_id)
);

create index if not exists room_invites_invitee_idx
  on public.room_invites(invitee_id, status);
create index if not exists room_invites_room_idx
  on public.room_invites(room_id);

alter table public.room_invites enable row level security;

drop policy if exists "room_invites_select_own" on public.room_invites;
create policy "room_invites_select_own" on public.room_invites
  for select to authenticated
  using (auth.uid() = invitee_id or auth.uid() = inviter_id);

grant select on public.room_invites to authenticated;

-- ---------------------------------------------------------------------------
-- 2. RPC : envoyer une invitation de salon à un ami
-- ---------------------------------------------------------------------------
create or replace function public.send_room_invite(
  p_room_id uuid,
  p_friend_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.rooms%rowtype;
  v_count integer;
  v_max integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  if p_friend_id = v_uid then
    raise exception 'CANNOT_INVITE_SELF';
  end if;

  select * into v_room from public.rooms where id = p_room_id;
  if not found then
    raise exception 'ROOM_NOT_FOUND';
  end if;
  if v_room.status <> 'lobby' then
    raise exception 'ROOM_NOT_LOBBY';
  end if;
  if not exists (
    select 1 from public.room_players
    where room_id = p_room_id and user_id = v_uid
  ) then
    raise exception 'NOT_IN_ROOM';
  end if;
  if not exists (
    select 1 from public.friendships
    where status = 'accepted'
      and (
        (requester_id = v_uid and addressee_id = p_friend_id)
        or (requester_id = p_friend_id and addressee_id = v_uid)
      )
  ) then
    raise exception 'NOT_FRIENDS';
  end if;
  if exists (
    select 1 from public.room_players
    where room_id = p_room_id and user_id = p_friend_id
  ) then
    raise exception 'ALREADY_IN_ROOM';
  end if;

  select count(*) into v_count
    from public.room_players where room_id = p_room_id;
  v_max := coalesce((v_room.settings->>'maxPlayers')::integer, 6);
  if v_count >= v_max then
    raise exception 'ROOM_FULL';
  end if;

  insert into public.room_invites(room_id, inviter_id, invitee_id, status)
  values (p_room_id, v_uid, p_friend_id, 'pending')
  on conflict (room_id, invitee_id) do update
    set inviter_id = excluded.inviter_id,
        status = 'pending',
        created_at = now(),
        updated_at = now();

  return jsonb_build_object('ok', true);
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. RPC : accepter ou refuser une invitation
-- ---------------------------------------------------------------------------
create or replace function public.respond_room_invite(
  p_invite_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.room_invites%rowtype;
  v_room public.rooms%rowtype;
  v_name text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;

  select * into v_inv from public.room_invites
    where id = p_invite_id for update;
  if not found then
    raise exception 'INVITE_NOT_FOUND';
  end if;
  if v_inv.invitee_id <> v_uid then
    raise exception 'NOT_INVITEE';
  end if;

  if v_inv.status = 'accepted' then
    select code into v_room.code from public.rooms where id = v_inv.room_id;
    return jsonb_build_object(
      'accepted', true,
      'room_id', v_inv.room_id,
      'code', v_room.code
    );
  end if;
  if v_inv.status <> 'pending' then
    raise exception 'INVITE_NOT_FOUND';
  end if;

  if not p_accept then
    update public.room_invites
      set status = 'declined', updated_at = now()
      where id = p_invite_id;
    return jsonb_build_object('accepted', false);
  end if;

  select * into v_room from public.rooms where id = v_inv.room_id;
  if not found then
    raise exception 'ROOM_NOT_FOUND';
  end if;
  select display_name into v_name from public.profiles where id = v_uid;

  perform public.join_room(v_room.code, coalesce(v_name, 'Joueur'));

  update public.room_invites
    set status = 'accepted', updated_at = now()
    where id = p_invite_id;
  -- Les autres invitations en attente pour ce joueur sont closes.
  update public.room_invites
    set status = 'declined', updated_at = now()
    where invitee_id = v_uid and status = 'pending' and id <> p_invite_id;

  return jsonb_build_object(
    'accepted', true,
    'room_id', v_inv.room_id,
    'code', v_room.code
  );
end;
$$;

grant execute on function public.send_room_invite(uuid, uuid) to authenticated;
grant execute on function public.respond_room_invite(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Realtime : les invitations arrivent instantanément chez l'invité
-- ---------------------------------------------------------------------------
alter publication supabase_realtime add table public.room_invites;
