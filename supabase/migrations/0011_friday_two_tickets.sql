-- ============================================================================
-- Rempart — L'Arène du Vendredi : deux tickets gratuits par semaine
--
-- Chaque compte reçoit désormais 2 Tickets du Vendredi par semaine (au lieu
-- d'un seul). Les lignes déjà créées pour la semaine en cours sont créditées
-- de 2 tickets ; les semaines suivantes naissent directement à 2.
-- ============================================================================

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

-- Crédite une seule fois les lignes existantes de la semaine en cours avec la
-- nouvelle dotation de 2 tickets (les semaines suivantes naissent à 2).
update public.friday_tickets
set tickets = 2,
    updated_at = now()
where week_key = public.friday_arena_week_key();
