-- RajitAPP: carga/actualizacion del calendario de FF Videosistemas (NO es migracion; idempotente).
-- Fuente: https://juegosmunicipales.lasrozas.es/es/team/view/9491#matches  (Futbol 7 Senior Primera Division 26/27)
-- goals_for/goals_against = desde el punto de vista de FF Videosistemas. Partidos sin publicar.
-- Sin ningun admin todavia, created_by queda a null (opcional desde 0057).
-- Cada semana: editar la lista de abajo (resultados / cambios de fecha u hora) y ejecutar de nuevo.
-- voting_closes_at: dia del partido + 4 dias (solo se aplica al INSERT; el upsert no la toca).

with admin as (
  select id from public.players where is_admin order by created_at limit 1
), v(jornada, played_on, kickoff, is_home, opponent, goals_for, goals_against, finished) as (
  values
    (1,  date '2026-10-18', time '14:00', false, 'Achanta FC',            3, 2, true),
    (2,  date '2026-10-25', time '16:30', true,  'Bayern De Moli FC',      1, 9, true),
    (3,  date '2026-11-08', time '12:45', false, 'Hangover 69',            2, 6, true),
    (4,  date '2026-11-15', time '11:30', true,  'Barrilete Cosmico',      6, 2, true),
    (5,  date '2026-11-22', time '19:00', false, 'Talarubias FC',          1, 2, true),
    (6,  date '2026-11-29', time '15:15', true,  'BLDR Legends',           2, 1, true),
    (7,  date '2026-12-13', time '19:00', false, 'Maccabi de Levantar CF.',3, 2, true),
    (8,  date '2026-12-20', time '17:45', true,  'Panchitos',              0, 0, false),
    (9,  date '2027-01-10', time '17:45', false, 'Milan Robao FC',         0, 0, false),
    (10, date '2027-01-17', time '15:15', false, 'Nilson FC',              0, 0, false),
    (11, date '2027-01-24', time '12:45', true,  'Sporting Monterozas',    0, 0, false),
    (12, date '2027-01-31', time '16:30', false, 'Real Matens',            0, 0, false)
),
-- La jornada solo es unica dentro de su temporada (0135): se actualiza la de la temporada de played_on y se inserta el resto.
upd as (
  update public.matches m
     set played_on = v.played_on, kickoff = v.kickoff, is_home = v.is_home,
         opponent = v.opponent, goals_for = v.goals_for, goals_against = v.goals_against, finished = v.finished,
         venue = 'La Dehesa - F7 Norte Recinto Ferial'
    from v
   where m.jornada = v.jornada
     and (select s.id from public.season_of(m.played_on) s) is not distinct from (select s.id from public.season_of(v.played_on) s)
  returning m.jornada, m.played_on, m.opponent, m.goals_for, m.goals_against, m.finished
), ins as (
  insert into public.matches
    (jornada, played_on, kickoff, is_home, opponent, goals_for, goals_against, finished,
     venue, published, voting_closes_at, created_by)
  select v.jornada, v.played_on, v.kickoff, v.is_home, v.opponent, v.goals_for, v.goals_against, v.finished,
         'La Dehesa - F7 Norte Recinto Ferial', false,
         ((v.played_on + 4)::timestamp at time zone 'Europe/Madrid'), admin.id
    from v left join admin on true
   where v.jornada not in (select jornada from upd)
  returning jornada, played_on, opponent, goals_for, goals_against, finished
)
select * from upd union all select * from ins order by jornada;
