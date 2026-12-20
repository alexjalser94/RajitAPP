-- RajitAPP 0063: el MOTE que se ve en toda la app es el usuario (Bronco), no el nombre real.
-- players.full_name guarda el nombre real del alta (no se muestra ni se puede cambiar);
-- players.display_name pasa a ser el usuario con la inicial en mayusculas y tampoco se edita.
-- Los perfiles pendientes (0060) siguen mostrando el mote que vino de WhatsApp en display_name.
alter table public.players add column full_name text;

update public.players set full_name = display_name where not pending;
update public.players
   set display_name = upper(left(username, 1)) || substr(username, 2)
 where not pending and user_id is not null;

-- redeem_invite (= 0057): el nombre que escribe el jugador es el real (full_name);
-- display_name = usuario con inicial en mayuscula.
create or replace function public.redeem_invite(p_code text, p_display_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invites;
  v_reusable boolean;
  v_email text;
  v_user text;
  v_id uuid;
begin
  if v_uid is null then raise exception 'no autenticado' using errcode = '42501'; end if;
  if exists (select 1 from public.players where user_id = v_uid) then
    raise exception 'ya tienes jugador';
  end if;
  select reusable into v_reusable from public.invites where code = p_code;
  if v_reusable then
    select * into v_inv from public.invites where code = p_code for share;
  else
    select * into v_inv from public.invites where code = p_code for update;
  end if;
  if not found or v_inv.reusable is distinct from v_reusable or v_inv.expires_at <= now()
     or (not v_inv.reusable and v_inv.used_at is not null) then
    raise exception 'invitacion invalida o caducada';
  end if;
  select email into v_email from auth.users where id = v_uid;
  if v_email is null or v_email not like ('%@' || public.synthetic_domain()) then
    raise exception 'cuenta sin email sintetico';
  end if;
  v_user := split_part(v_email, '@', 1);

  if v_inv.player_id is null then
    insert into public.players (user_id, username, display_name, full_name, is_admin)
    values (v_uid, v_user, upper(left(v_user, 1)) || substr(v_user, 2), p_display_name, v_inv.is_admin)
    returning id into v_id;
  else
    update public.players set user_id = v_uid, username = v_user,
                              display_name = upper(left(v_user, 1)) || substr(v_user, 2),
                              full_name = p_display_name,
                              is_admin = is_admin or v_inv.is_admin
     where id = v_inv.player_id and user_id is null returning id into v_id;
    if v_id is null then raise exception 'jugador ya vinculado'; end if;
  end if;

  if not v_inv.reusable then
    update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  end if;
  return v_id;
end $$;

-- update_profile (misma firma): el nombre ya no se cambia; p_display_name se ignora.
create or replace function public.update_profile(p_display_name text, p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'completa primero tu perfil' using errcode = '42501';
  end if;
  if p_display_name is null or char_length(btrim(p_display_name)) not between 1 and 40 then
    raise exception 'nombre invalido: 1 a 40 caracteres';
  end if;
  perform public.check_profile(p_positions, p_avatar_path);
  perform public.check_avatar(p_avatar_path);
  update public.players
     set positions = p_positions, avatar_path = p_avatar_path
   where id = v_me;
end $$;

-- claim_pending_player (= 0060): la cuenta nueva conserva su mote (usuario) y su nombre real.
create or replace function public.claim_pending_player(p_pending uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_me public.players;
  v_t public.players;
begin
  if auth.uid() is null then raise exception 'sin permiso' using errcode = '42501'; end if;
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
  delete from public.players where id = v_me.id;
  update public.players
     set user_id = auth.uid(), username = v_me.username, display_name = v_me.display_name,
         full_name = v_me.full_name,
         is_admin = is_admin or v_me.is_admin, pending = false, profile_completed = false
   where id = p_pending;
  return p_pending;
end $$;

revoke execute on function public.redeem_invite(text, text), public.update_profile(text, public.player_position[], text),
  public.claim_pending_player(uuid) from public, anon;
grant execute on function public.redeem_invite(text, text), public.update_profile(text, public.player_position[], text),
  public.claim_pending_player(uuid) to authenticated;
