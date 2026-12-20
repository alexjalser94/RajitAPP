-- RajitAPP 0065: el mote visible es @usuario (ej. @bronco), en toda la app. Sustituye la inicial en
-- mayuscula de 0063. Los pendientes (0060) conservan el mote de WhatsApp hasta que se reclaman.
update public.players set display_name = '@' || username where not pending and user_id is not null;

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
    values (v_uid, v_user, '@' || v_user, p_display_name, v_inv.is_admin)
    returning id into v_id;
  else
    update public.players set user_id = v_uid, username = v_user, display_name = '@' || v_user,
                              full_name = p_display_name, is_admin = is_admin or v_inv.is_admin
     where id = v_inv.player_id and user_id is null returning id into v_id;
    if v_id is null then raise exception 'jugador ya vinculado'; end if;
  end if;

  if not v_inv.reusable then
    update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  end if;
  return v_id;
end $$;
revoke execute on function public.redeem_invite(text, text) from public, anon;
grant execute on function public.redeem_invite(text, text) to authenticated;
