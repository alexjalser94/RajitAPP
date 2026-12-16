-- Una sola hora de apertura para la aplicación y la recepción de papeletas.
-- Convertir primero el inicio de Madrid a UTC permite sumar una hora real,
-- incluso si hay cambio de horario entre el inicio y la apertura.
alter table public.matches
  add column voting_opens_at timestamptz generated always as (
    ((((played_on + kickoff) at time zone 'Europe/Madrid') at time zone 'UTC') + interval '1 hour')
      at time zone 'UTC'
  ) stored;

alter table public.match_signups
  drop constraint match_signups_signup_role_check,
  add constraint match_signups_signup_role_check
    check (signup_role in ('player', 'coach', 'spectator'));

create or replace function public.signup_match(p_match uuid, p_signup_role text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_signup_role is null or p_signup_role not in ('player', 'coach', 'spectator') then
    raise exception 'Elige Jugador, DT o Espectador.';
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

  -- La presencia como espectador se registra solo en la convocatoria.
  if p_role is not null and v_signup_role <> 'spectator' then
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

create or replace function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb, p_rival_score numeric default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches;
  v_expected uuid[];
  v_got uuid[];
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;

  select * into v_m from public.matches where id = p_match;
  if not found or not v_m.published then
    raise exception 'partido no disponible';
  end if;
  if now() >= v_m.voting_closes_at then
    raise exception 'votacion cerrada';
  end if;
  if v_m.voting_opens_at is null then
    raise exception 'Un administrador debe indicar la hora de inicio del partido.';
  end if;
  if now() < v_m.voting_opens_at then
    raise exception 'La votación se abre una hora después del inicio del partido.';
  end if;
  if not exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'no asististe al partido';
  end if;
  if jsonb_typeof(p_ratings) is distinct from 'array' or jsonb_typeof(p_awards) is distinct from 'object' then
    raise exception 'formato invalido';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where e->>'kind' is null or e->>'kind' not in ('player', 'coach')) then
    raise exception 'kind invalido';
  end if;

  -- Jugadores: exactamente los 'played' menos yo, una vez cada uno (lesionados no puntuables).
  select coalesce(array_agg(player_id order by player_id), '{}') into v_expected
    from public.attendance where match_id = p_match and role = 'played' and player_id <> v_me;
  select coalesce(array_agg((e->>'target_id')::uuid order by (e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'player';
  if v_got is distinct from v_expected then
    raise exception 'debes puntuar una vez a cada jugador que jugo, sin incluirte';
  end if;

  -- DT: obligatorio si existe y no soy yo.
  select coalesce(array_agg((e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'coach';
  if v_got is distinct from (case when v_m.coach_player_id is null or v_m.coach_player_id = v_me
                                  then '{}'::uuid[] else array[v_m.coach_player_id] end) then
    raise exception 'puntuacion de DT invalida';
  end if;

  -- Nota sobre el valor original (antes del redondeo de numeric(3,1)): -2..10 en pasos de 0.5.
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where jsonb_typeof(e->'score') is distinct from 'number'
                or (e->>'score')::numeric not between -2 and 10
                or mod((e->>'score')::numeric * 2, 1) <> 0) then
    raise exception 'nota invalida: -2 a 10 en pasos de 0.5';
  end if;

  -- Nota opcional al rival: 0..10 en pasos de 0.5.
  if p_rival_score is not null and (p_rival_score not between 0 and 10 or mod(p_rival_score * 2, 1) <> 0) then
    raise exception 'nota de rival invalida: 0 a 10 en pasos de 0.5';
  end if;

  -- Premios: los tres, cada uno a un jugador que jugo (no a uno mismo).
  if (select count(*) from jsonb_object_keys(p_awards)) <> 3
     or not (p_awards ?& array['mvp', 'dandy', 'vaya_dia']) then
    raise exception 'premios invalidos: mvp, dandy y vaya_dia';
  end if;
  if exists (select 1 from jsonb_each_text(p_awards) a
             where a.value::uuid = v_me
                or not exists (select 1 from public.attendance t
                               where t.match_id = p_match and t.role = 'played' and t.player_id = a.value::uuid)) then
    raise exception 'premio a un jugador no valido';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador.
  begin
    insert into public.ballots (match_id, voter_id) values (p_match, v_me);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;

  -- Insignias (tipo correcto, DT sin insignias) y comentario <=280 los valida la tabla/trigger.
  insert into public.ratings (match_id, target_id, kind, score, comment, pos_badge, neg_badge)
  select p_match, (e->>'target_id')::uuid, (e->>'kind')::public.rating_kind, (e->>'score')::numeric,
         nullif(btrim(e->>'comment'), ''), e->>'pos_badge', e->>'neg_badge'
    from jsonb_array_elements(p_ratings) e;

  insert into public.award_votes (match_id, award, target_id)
  select p_match, a.key::public.award, a.value::uuid from jsonb_each_text(p_awards) a;

  -- Sin autor ni fecha ni vinculo con el recibo (igual que ratings).
  if p_rival_score is not null then
    insert into public.rival_ratings (match_id, score) values (p_match, p_rival_score);
  end if;
end $$;

revoke execute on function public.signup_match(uuid, text),
  public.confirm_attendance(uuid, uuid, public.attendance_role),
  public.submit_ballot(uuid, jsonb, jsonb, numeric) from public, anon, authenticated;
grant execute on function public.signup_match(uuid, text),
  public.confirm_attendance(uuid, uuid, public.attendance_role),
  public.submit_ballot(uuid, jsonb, jsonb, numeric) to authenticated;
