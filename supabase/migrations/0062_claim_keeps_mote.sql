-- RajitAPP 0062: al reclamar un perfil pendiente se conserva el MOTE de la convocatoria (display_name del
-- pendiente); el nombre con el que se dio de alta no lo pisa. Misma firma y permisos que en 0060.
create or replace function public.claim_pending_player(p_pending uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_me public.players;
  v_t public.players;
begin
  if auth.uid() is null then raise exception 'sin permiso' using errcode = '42501'; end if;
  -- Bloqueo en orden de id para evitar interbloqueos.
  perform 1 from public.players
   where id in (p_pending, (select id from public.players where user_id = auth.uid()))
   order by id for update;
  select * into v_me from public.players where user_id = auth.uid() and active;
  if not found or v_me.profile_completed or v_me.pending then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  select * into v_t from public.players where id = p_pending;
  if not found or not v_t.pending or v_t.user_id is not null then
    raise exception 'Ese perfil ya no está disponible.';
  end if;
  if exists (select 1 from public.attendance where player_id = v_me.id)
     or exists (select 1 from public.match_signups where player_id = v_me.id)
     or exists (select 1 from public.ballots where voter_id = v_me.id)
     or exists (select 1 from public.month_ballots where voter_id = v_me.id)
     or exists (select 1 from public.matches where coach_player_id = v_me.id or created_by = v_me.id)
     or exists (select 1 from public.match_lineup_positions where player_id = v_me.id)
     or exists (select 1 from public.player_aliases where player_id = v_me.id)
     or exists (select 1 from public.suggestions where player_id = v_me.id)
     or exists (select 1 from public.honorary_trophies where player_id = v_me.id)
     or exists (select 1 from public.invites where player_id = v_me.id and used_at is null) then
    raise exception 'Tu perfil ya tiene actividad.';
  end if;
  -- Borrar primero (unique user_id/username). Arrastra solo filas propias sin historial
  -- (notifications, player_trophies, invitación ya usada que lo precreó).
  delete from public.players where id = v_me.id;
  update public.players
     set user_id = auth.uid(), username = v_me.username,
         is_admin = is_admin or v_me.is_admin, pending = false, profile_completed = false
   where id = p_pending;
  return p_pending;
end $$;
revoke execute on function public.claim_pending_player(uuid) from public, anon, authenticated;
grant execute on function public.claim_pending_player(uuid) to authenticated;
