-- Buzón de mejoras y sugerencias: cada miembro escribe, los administradores leen.
-- No es un voto: lleva autor a propósito y no se relaciona con ballots ni valoraciones.
create table public.suggestions (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.players on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  done boolean not null default false
);
alter table public.suggestions enable row level security;
revoke all on public.suggestions from public, anon, authenticated;
grant select on public.suggestions to authenticated;
create policy suggestions_select on public.suggestions for select to authenticated
  using (public.is_member() and (public.is_admin() or player_id = public.me()));

create function public.submit_suggestion(p_body text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  if p_body is null or char_length(btrim(p_body)) not between 1 and 1000 then
    raise exception 'Escribe entre 1 y 1000 caracteres.';
  end if;
  -- Freno sencillo contra abuso: 5 al día por jugador.
  if (select count(*) from public.suggestions
       where player_id = v_me and created_at > now() - interval '1 day') >= 5 then
    raise exception 'Has enviado demasiadas sugerencias hoy. Inténtalo mañana.';
  end if;
  insert into public.suggestions (player_id, body) values (v_me, btrim(p_body));
end $$;

create function public.set_suggestion_done(p_id uuid, p_done boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.suggestions set done = coalesce(p_done, false) where id = p_id;
end $$;

revoke execute on function public.submit_suggestion(text), public.set_suggestion_done(uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.submit_suggestion(text), public.set_suggestion_done(uuid, boolean)
  to authenticated;
