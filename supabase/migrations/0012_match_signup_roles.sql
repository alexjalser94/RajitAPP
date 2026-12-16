-- La convocatoria muestra las inscripciones activas sin exponer recibos ni votos.
alter table public.match_signups
  add column signup_role text not null default 'player'
    check (signup_role in ('player', 'coach'));

create unique index match_signups_one_coach on public.match_signups (match_id)
  where signup_role = 'coach' and status in ('approved', 'attended');

create function public.signup_match(p_match uuid, p_signup_role text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_signup_role is null or p_signup_role not in ('player', 'coach') then
    raise exception 'Elige Jugador o DT.';
  end if;
  if not exists (select 1 from public.matches
                 where id = p_match and played_on >= current_date and not finished) then
    raise exception 'partido no disponible para inscripcion';
  end if;
  if exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'ya estás en la alineación';
  end if;
  insert into public.match_signups (match_id, player_id, signup_role)
  values (p_match, v_me, p_signup_role)
  on conflict do nothing;
end $$;

-- Conserva el contrato anterior para sesiones con la versión anterior de la app.
create or replace function public.signup_match(p_match uuid) returns void
language sql security definer set search_path = '' as $$
  select public.signup_match(p_match, 'player'::text)
$$;

create function public.match_signup_roster(p_match uuid)
returns table (player_id uuid, display_name text, signup_role text, status text)
language sql stable security definer set search_path = '' as $$
  select s.player_id, p.display_name, s.signup_role, s.status
    from public.match_signups s
    join public.players p on p.id = s.player_id
    join public.matches m on m.id = s.match_id
   where m.id = p_match
     and public.is_member()
     and (m.published or public.is_admin() or (m.played_on >= current_date and not m.finished))
     and s.status in ('pending', 'approved', 'attended')
   order by s.created_at, s.player_id
$$;

-- El DT oficial se registra en el partido, como en la edición manual.
create or replace function public.confirm_attendance(p_match uuid, p_player uuid, p_role public.attendance_role)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_match public.matches;
  v_signup_role text;
  v_attendance_role public.attendance_role;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_match from public.matches where id = p_match for update;
  if not found or v_match.played_on > current_date then
    raise exception 'el partido aún no se ha jugado';
  end if;
  select s.signup_role into v_signup_role from public.match_signups s
   where s.match_id = p_match and s.player_id = p_player and s.status = 'approved'
   for update;
  if not found then raise exception 'inscripción no aprobada'; end if;

  if p_role is not null then
    if v_signup_role = 'coach' then
      if v_match.coach_player_id is not null and v_match.coach_player_id <> p_player then
        raise exception 'El partido ya tiene un DT asignado.';
      end if;
      select a.role into v_attendance_role from public.attendance a
       where a.match_id = p_match and a.player_id = p_player;
      if v_match.coach_player_id is null or v_attendance_role is distinct from 'injured_bench' then
        if exists (select 1 from public.ballots where match_id = p_match) then
          raise exception 'alineación cerrada: ya hay votos';
        end if;
        if v_match.published then
          raise exception 'Despublica la votación antes de asignar el DT.';
        end if;
        update public.matches set coach_player_id = p_player where id = p_match;
        -- La asistencia permite votar. Como DT, no forma parte de quienes jugaron.
        insert into public.attendance (match_id, player_id, role) values (p_match, p_player, 'injured_bench')
        on conflict (match_id, player_id) do update set role = excluded.role;
      end if;
    else
      insert into public.attendance (match_id, player_id, role) values (p_match, p_player, p_role)
      on conflict (match_id, player_id) do update set role = excluded.role;
    end if;
  end if;
  update public.match_signups
     set status = case when p_role is null then 'absent' else 'attended' end
   where match_id = p_match and player_id = p_player;
end $$;

revoke execute on function public.signup_match(uuid, text), public.match_signup_roster(uuid)
  from public, anon, authenticated;
grant execute on function public.signup_match(uuid, text), public.match_signup_roster(uuid)
  to authenticated;
