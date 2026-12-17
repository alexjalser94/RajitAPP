-- Informe propio de goles y tarjetas por partido. Sin autor de escritura,
-- sin fecha y sin relación con ballots ni votos.
create table public.match_reports (
  match_id uuid not null,
  player_id uuid not null,
  goals smallint not null default 0 check (goals between 0 and 30),
  yellow_cards smallint not null default 0 check (yellow_cards between 0 and 2),
  red_card boolean not null default false,
  primary key (match_id, player_id),
  foreign key (match_id, player_id) references public.attendance (match_id, player_id) on delete cascade
);
alter table public.match_reports enable row level security;
revoke all on public.match_reports from public, anon, authenticated;
grant select on public.match_reports to authenticated;
create policy match_reports_select on public.match_reports for select to authenticated
  using (public.is_member() and (public.is_admin()
    or exists (select 1 from public.matches m where m.id = match_id and m.published)));

-- El jugador informa de lo suyo; el admin puede corregir el de cualquiera.
create function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_target uuid;
  v_role public.attendance_role;
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  v_target := coalesce(p_player, v_me);
  if v_target <> v_me and not public.is_admin() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  if not exists (select 1 from public.matches where id = p_match and published and finished) then
    raise exception 'partido no disponible';
  end if;
  select a.role into v_role from public.attendance a
   where a.match_id = p_match and a.player_id = v_target;
  if not found then raise exception 'no estás en la alineación'; end if;
  if v_role <> 'played' and coalesce(p_goals, 0) > 0 then
    raise exception 'solo quien jugó anota goles';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card)
  values (p_match, v_target, coalesce(p_goals, 0), coalesce(p_yellow, 0), coalesce(p_red, false))
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card;
end $$;

-- El admin añade a alguien directamente aprobado a la convocatoria.
create function public.admin_add_signup(p_match uuid, p_player uuid, p_role text default 'player')
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_role is null or p_role not in ('player', 'coach', 'spectator') then
    raise exception 'Elige Jugador, DT o Espectador.';
  end if;
  if not exists (select 1 from public.matches where id = p_match) then
    raise exception 'partido no disponible';
  end if;
  if not exists (select 1 from public.players where id = p_player) then
    raise exception 'jugador no válido';
  end if;
  if p_role = 'coach' and exists (
       select 1 from public.match_signups
        where match_id = p_match and player_id <> p_player and signup_role = 'coach'
          and status in ('approved', 'attended')) then
    raise exception 'El partido ya tiene un DT asignado.';
  end if;
  insert into public.match_signups (match_id, player_id, signup_role, status)
  values (p_match, p_player, p_role, 'approved')
  on conflict (match_id, player_id) do update
    set signup_role = excluded.signup_role, status = 'approved';
end $$;

revoke execute on function public.set_match_report(uuid, int, int, boolean, uuid),
  public.admin_add_signup(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.set_match_report(uuid, int, int, boolean, uuid),
  public.admin_add_signup(uuid, uuid, text) to authenticated;
