-- RajitAPP 0002: helpers, RLS, grants y storage.
-- Auth: confirmacion de email DESACTIVADA (emails sinteticos username@rajit.invalid).
-- El signup abierto no da acceso: sin fila en players (redeem_invite) todo devuelve vacio/denegado.

create function public.me() returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.players where user_id = auth.uid() and active
$$;

-- Miembro = jugador activo con perfil completo.
create function public.is_member() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.players
                 where user_id = auth.uid() and active and profile_completed)
$$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.players
                 where user_id = auth.uid() and active and is_admin)
$$;

alter table public.players       enable row level security;
alter table public.invites       enable row level security;
alter table public.matches       enable row level security;
alter table public.attendance    enable row level security;
alter table public.ballots       enable row level security;
alter table public.badges        enable row level security;
alter table public.ratings       enable row level security;
alter table public.award_votes   enable row level security;
alter table public.month_polls   enable row level security;
alter table public.month_ballots enable row level security;
alter table public.month_votes   enable row level security;

-- Partimos de cero: anon no ve nada; authenticated solo lo concedido abajo.
revoke all on all tables in schema public from anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;

-- players: lectura; sin UPDATE directo (perfil solo via RPC complete_profile/update_profile).
grant select on public.players to authenticated;
create policy players_select on public.players for select to authenticated
  using (public.is_member() or user_id = auth.uid());

grant select on public.badges to authenticated;
create policy badges_select on public.badges for select to authenticated using (true);

grant select, insert, update, delete on public.matches, public.attendance, public.month_polls to authenticated;

create policy matches_select on public.matches for select to authenticated
  using (public.is_member() and (published or public.is_admin()));
create policy matches_admin on public.matches for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy attendance_select on public.attendance for select to authenticated
  using (public.is_member() and (public.is_admin()
         or exists (select 1 from public.matches m where m.id = match_id and m.published)));
create policy attendance_admin on public.attendance for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy month_polls_select on public.month_polls for select to authenticated using (public.is_member());
create policy month_polls_admin on public.month_polls for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

grant select, insert, update, delete on public.invites to authenticated;
create policy invites_admin on public.invites for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Votos: sin acceso directo (solo RPC). Recibos: cada uno ve el suyo.
grant select on public.ballots, public.month_ballots to authenticated;
create policy ballots_own on public.ballots for select to authenticated using (voter_id = public.me());
create policy month_ballots_own on public.month_ballots for select to authenticated using (voter_id = public.me());

-- Storage: avatares en <auth.uid()>/fichero, max 2 MB, solo imagenes.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', false, 2097152, array['image/*'])
on conflict (id) do nothing;

-- Lectura: miembros, o la propia carpeta (jugador sin perfil completo ve su foto).
-- Escritura: propia carpeta y con fila en players (signup sin invitacion no sube nada).
-- Path traversal probado (2026-12-16, Storage local v1.109.3): '..', '%2e%2e', '//', './', '\', '%5c',
-- '%252e' no escapan de la carpeta propia (403 por RLS, 400 InvalidKey, o normalizados dentro de ella).
-- foldername() opera sobre el name ya normalizado por Storage. Repetir al subir de version de Storage.
create policy avatars_read on storage.objects for select to authenticated
  using (bucket_id = 'avatars'
         and (public.is_member() or (storage.foldername(name))[1] = auth.uid()::text));
create policy avatars_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text
              and public.me() is not null);
create policy avatars_update on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text
         and public.me() is not null)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text
              and public.me() is not null);
create policy avatars_delete on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text
         and public.me() is not null);
