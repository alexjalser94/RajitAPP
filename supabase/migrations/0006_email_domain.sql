-- Supabase hospedado rechaza @rajit.invalid (email_address_invalid en signup).
-- Dominio sintetico nuevo; debe coincidir con SYNTHETIC_EMAIL_DOMAIN en lib/supabase/client.ts.
create or replace function public.synthetic_domain() returns text
language sql immutable set search_path = '' as $$ select 'rajitapp.vercel.app' $$;
revoke execute on function public.synthetic_domain() from public, anon, authenticated;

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
    insert into public.players (user_id, username, display_name)
    values (v_uid, split_part(v_email, '@', 1), p_display_name) returning id into v_id;
  else
    update public.players set user_id = v_uid, username = split_part(v_email, '@', 1),
                              display_name = p_display_name
     where id = v_inv.player_id and user_id is null returning id into v_id;
    if v_id is null then raise exception 'jugador ya vinculado'; end if;
  end if;

  update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  return v_id;
end $$;

-- p_username debe ser el de acceso (username@<synthetic_domain>); cambiarlo romperia el login.
create or replace function public.complete_profile(p_username text, p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_email text;
begin
  if v_me is null then raise exception 'sin jugador' using errcode = '42501'; end if;
  perform public.check_profile(p_positions, p_avatar_path);
  perform public.check_avatar(p_avatar_path);
  if p_username is null or p_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'usuario invalido: 3-20 de a-z, 0-9, _';
  end if;
  if exists (select 1 from public.players where username = p_username and id <> v_me) then
    raise exception 'usuario en uso';
  end if;
  select email into v_email from auth.users where id = auth.uid();
  if v_email is distinct from p_username || '@' || public.synthetic_domain() then
    raise exception 'el usuario debe coincidir con el de acceso';
  end if;
  update public.players
     set username = p_username, positions = p_positions, avatar_path = p_avatar_path,
         profile_completed = true
   where id = v_me;
end $$;

-- create or replace conserva privilegios, pero se reafirman por seguridad.
revoke execute on function public.redeem_invite(text, text),
  public.complete_profile(text, public.player_position[], text) from public, anon;
grant execute on function public.redeem_invite(text, text),
  public.complete_profile(text, public.player_position[], text) to authenticated;
