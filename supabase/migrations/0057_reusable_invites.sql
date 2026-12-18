-- RajitAPP 0057: invitaciones reutilizables (un enlace para todos los admins, otro para jugadores).
-- Reutilizable: nunca se marca como usada, solo caduca; cada canje crea un jugador nuevo con el
-- rol de la invitacion. Solo sin player_id (un jugador precreado solo se vincula una vez).
-- matches.created_by: opcional y on delete set null, para conservar el calendario aunque se borre
-- el jugador que lo creo (lanzamiento: supabase/ops/wipe_test_data.sql). Solo se escribe, nunca se lee.
alter table public.matches alter column created_by drop not null;
alter table public.matches drop constraint matches_created_by_fkey,
  add constraint matches_created_by_fkey foreign key (created_by) references public.players on delete set null;

alter table public.invites add column reusable boolean not null default false;
alter table public.invites add constraint invites_reusable_no_player
  check (not reusable or player_id is null);

-- redeem_invite (= 0011 + reusable). Concurrencia: la de un solo uso se bloquea con FOR UPDATE
-- (serializa y evita doble canje); la reutilizable con FOR SHARE (los canjes simultaneos no se
-- esperan entre si; solo impide borrarla/editarla a mitad de canje). Doble canje del mismo
-- usuario en paralelo: lo frena players.user_id unique.
create or replace function public.redeem_invite(p_code text, p_display_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invites;
  v_reusable boolean;
  v_email text;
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
  -- Revalidar tras el bloqueo: reusable pudo cambiar entre la lectura y el bloqueo.
  if not found or v_inv.reusable is distinct from v_reusable or v_inv.expires_at <= now()
     or (not v_inv.reusable and v_inv.used_at is not null) then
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

  if not v_inv.reusable then
    update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  end if;
  return v_id;
end $$;

revoke execute on function public.redeem_invite(text, text) from public, anon;
grant execute on function public.redeem_invite(text, text) to authenticated;
