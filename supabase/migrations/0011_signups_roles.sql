-- RajitAPP 0011: invitaciones con rol, inscripcion a partidos con aprobacion admin,
-- confirmacion de asistencia y alineacion congelada con el primer voto.
-- match_signups no se relaciona con ballots ni con votos (anonimato intacto).

-- 1. Rol en la invitacion.
alter table public.invites add column is_admin boolean not null default false;

-- 2. redeem_invite (copia de 0006): hereda el rol de la invitacion; nunca degrada.
create or replace function public.redeem_invite(p_code text, p_display_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invites;
  v_email text;
  v_id uuid;
begin
  if v_uid is null then raise exception 'no autenticado' using errcode = '42501'; end if;
  if exists (select 1 from public.players where user_id = v_uid) then
    raise exception 'ya tienes jugador';
  end if;
  select * into v_inv from public.invites where code = p_code for update;
  if not found or v_inv.used_at is not null or v_inv.expires_at <= now() then
    raise exception 'invitacion invalida o caducada';
  end if;
  select email into v_email from auth.users where id = v_uid;
  if v_email is null or v_email not like ('%@' || public.synthetic_domain()) then
    raise exception 'cuenta sin email sintetico';
  end if;

  if v_inv.player_id is null then
    insert into public.players (user_id, username, display_name, is_admin)
    values (v_uid, split_part(v_email, '@', 1), p_display_name, v_inv.is_admin) returning id into v_id;
  else
    update public.players set user_id = v_uid, username = split_part(v_email, '@', 1),
                              display_name = p_display_name,
                              is_admin = is_admin or v_inv.is_admin
     where id = v_inv.player_id and user_id is null returning id into v_id;
    if v_id is null then raise exception 'jugador ya vinculado'; end if;
  end if;

  update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  return v_id;
end $$;

revoke execute on function public.redeem_invite(text, text) from public, anon;
grant execute on function public.redeem_invite(text, text) to authenticated;

-- 3. Inscripciones. Solo lectura directa; escritura via RPC.
create table public.match_signups (
  match_id uuid not null references public.matches on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'attended', 'absent')),
  created_at timestamptz not null default now(),
  primary key (match_id, player_id)
);
alter table public.match_signups enable row level security;
revoke all on public.match_signups from public, anon, authenticated;
grant select on public.match_signups to authenticated;
create policy match_signups_select on public.match_signups for select to authenticated
  using (player_id = public.me() or public.is_admin());

-- 4. El miembro se apunta a un partido proximo.
create function public.signup_match(p_match uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.matches
                 where id = p_match and played_on >= current_date and not finished) then
    raise exception 'partido no disponible para inscripcion';
  end if;
  if exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'ya estás en la alineación';
  end if;
  -- Idempotente: una rechazada sigue rechazada.
  insert into public.match_signups (match_id, player_id) values (p_match, v_me)
  on conflict do nothing;
end $$;

-- 5. Admin aprueba o rechaza.
create function public.review_signup(p_match uuid, p_player uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.match_signups
     set status = case when p_approve then 'approved' else 'rejected' end
   where match_id = p_match and player_id = p_player and status = 'pending';
  if not found then raise exception 'inscripción no pendiente'; end if;
end $$;

-- 6. Admin confirma asistencia tras el partido (p_role null = no vino).
create function public.confirm_attendance(p_match uuid, p_player uuid, p_role public.attendance_role)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.matches where id = p_match and played_on <= current_date) then
    raise exception 'el partido aún no se ha jugado';
  end if;
  if not exists (select 1 from public.match_signups
                 where match_id = p_match and player_id = p_player and status = 'approved') then
    raise exception 'inscripción no aprobada';
  end if;
  if p_role is not null then
    insert into public.attendance (match_id, player_id, role) values (p_match, p_player, p_role)
    on conflict (match_id, player_id) do update set role = excluded.role;
  end if;
  update public.match_signups
     set status = case when p_role is null then 'absent' else 'attended' end
   where match_id = p_match and player_id = p_player;
end $$;

revoke execute on function public.signup_match(uuid),
  public.review_signup(uuid, uuid, boolean),
  public.confirm_attendance(uuid, uuid, public.attendance_role) from public, anon;
grant execute on function public.signup_match(uuid),
  public.review_signup(uuid, uuid, boolean),
  public.confirm_attendance(uuid, uuid, public.attendance_role) to authenticated;

-- 8. Los miembros ven partidos proximos aunque no esten publicados (para apuntarse).
-- attendance_select sigue exigiendo published: la alineacion no se ve hasta publicar.
drop policy matches_select on public.matches;
create policy matches_select on public.matches for select to authenticated
  using (public.is_member() and (published or public.is_admin()
         or (played_on >= current_date and not finished)));

-- 9. Alineacion congelada con el primer recibo.
create function public.attendance_frozen() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_match uuid := coalesce(new.match_id, old.match_id);
begin
  -- Borrado en cascada del partido: no bloquear.
  if not exists (select 1 from public.matches where id = v_match) then
    return coalesce(new, old);
  end if;
  -- ponytail: check-then-act sin bloqueo; un voto concurrente con una edicion de
  -- alineacion puede colarse. Aceptado (un admin, pocos usuarios); FOR SHARE en matches si importa.
  if exists (select 1 from public.ballots where match_id = v_match)
     or (tg_op = 'UPDATE' and exists (select 1 from public.ballots where match_id = old.match_id)) then
    raise exception 'alineación cerrada: ya hay votos';
  end if;
  return coalesce(new, old);
end $$;
revoke execute on function public.attendance_frozen() from public, anon, authenticated;

create trigger attendance_frozen before insert or update or delete on public.attendance
  for each row execute function public.attendance_frozen();
