begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

-- Fixtures: p1..p3 miembros. m1 2-1 Alfa, m2 3-0 Beta (votaciones con umbral), m3 0-4 Alfa (solo 2 recibos).
insert into auth.users (id, email)
select ('a6000000-0000-0000-0000-00000000000' || n)::uuid, 't6' || n || '@rajitapp.vercel.app'
  from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b6000000-0000-0000-0000-00000000000' || n)::uuid, ('a6000000-0000-0000-0000-00000000000' || n)::uuid,
       't6' || n, 'T6 ' || n, '{MC}', 'x/a.png', true
  from generate_series(1, 3) n;

insert into public.matches (id, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at, created_by)
values
  ('c6000000-0000-0000-0000-000000000001', date_trunc('year', current_date)::date + 1, 'Alfa', 2, 1, true, true, now() - interval '1 day', 'b6000000-0000-0000-0000-000000000001'),
  ('c6000000-0000-0000-0000-000000000002', date_trunc('year', current_date)::date + 2, 'Beta', 3, 0, true, true, now() - interval '1 day', 'b6000000-0000-0000-0000-000000000001'),
  ('c6000000-0000-0000-0000-000000000003', date_trunc('year', current_date)::date + 3, 'Alfa', 0, 4, true, true, now() - interval '1 day', 'b6000000-0000-0000-0000-000000000001');
update public.matches set coach_player_id = 'b6000000-0000-0000-0000-000000000001'
 where id = 'c6000000-0000-0000-0000-000000000003';

insert into public.attendance (match_id, player_id, role)
select ('c6000000-0000-0000-0000-00000000000' || m)::uuid, ('b6000000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 3) m cross join generate_series(1, 3) p
 where not (m = 3 and p = 1);
update public.attendance set goalkeeper = true
 where match_id = 'c6000000-0000-0000-0000-000000000002' and player_id = 'b6000000-0000-0000-0000-000000000001';

-- Ausencia con motivo privado: no debe aparecer en el Wrapped.
insert into public.match_signups (match_id, player_id, status, absence_reason)
values ('c6000000-0000-0000-0000-000000000003', 'b6000000-0000-0000-0000-000000000001', 'absent', 'lesion');

insert into public.match_reports (match_id, player_id, goals, yellow_cards, pen_scored)
values ('c6000000-0000-0000-0000-000000000001', 'b6000000-0000-0000-0000-000000000001', 2, 1, 1);
insert into public.match_reports (match_id, player_id, red_card, red_reason)
values ('c6000000-0000-0000-0000-000000000002', 'b6000000-0000-0000-0000-000000000001', true, 'hablar');
insert into public.match_assists (match_id, assister_id, scorer_id, n) values
  ('c6000000-0000-0000-0000-000000000001', 'b6000000-0000-0000-0000-000000000002', 'b6000000-0000-0000-0000-000000000001', 1),
  ('c6000000-0000-0000-0000-000000000002', 'b6000000-0000-0000-0000-000000000001', 'b6000000-0000-0000-0000-000000000002', 1);
-- 0055: counted se deriva; los inserts directos lo recalculan.
update public.match_assists ma set counted = (select e.counted from public.effective_assists(ma.match_id) e
  where e.assister_id = ma.assister_id and e.scorer_id = ma.scorer_id);
update public.match_reports r set assists = (select sum(ma.counted) from public.match_assists ma
  where ma.match_id = r.match_id and ma.assister_id = r.player_id)
 where exists (select 1 from public.match_assists ma where ma.match_id = r.match_id and ma.assister_id = r.player_id);


insert into public.ballots (match_id, voter_id)
select ('c6000000-0000-0000-0000-00000000000' || m)::uuid, ('b6000000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 3) m cross join generate_series(1, 3) p
 where m < 3 or p < 3;
insert into public.ratings (match_id, target_id, kind, score, comment)
select ('c6000000-0000-0000-0000-00000000000' || m)::uuid, ('b6000000-0000-0000-0000-00000000000' || p)::uuid,
       'player', 8, case when m = 1 and p = 1 and k = 1 then 'Bien' end
  from generate_series(1, 2) m cross join generate_series(1, 2) p cross join generate_series(1, 3) k;
-- m3 (2 recibos): p2 recibe votos MVP, pero no cuenta (bajo umbral).
insert into public.ratings (match_id, target_id, kind, score)
select 'c6000000-0000-0000-0000-000000000003', 'b6000000-0000-0000-0000-000000000002', 'player', 10
  from generate_series(1, 2);
insert into public.award_votes (match_id, award, target_id)
select ('c6000000-0000-0000-0000-00000000000' || m)::uuid, 'mvp', ('b6000000-0000-0000-0000-00000000000' || p)::uuid
  from (values (1, 1), (1, 1), (2, 1), (2, 1), (3, 2), (3, 2)) v(m, p);

insert into public.player_trophies (player_id, trophy_key, unlocked_at) values
  ('b6000000-0000-0000-0000-000000000001', 'debutante', now()),
  ('b6000000-0000-0000-0000-000000000001', 'notable', now() - interval '2 years');

select ok(not has_function_privilege('anon', 'public.season_wrapped(int, uuid)', 'execute'), 'anon sin season_wrapped');
select ok(has_function_privilege('authenticated', 'public.season_wrapped(int, uuid)', 'execute'), 'authenticated con season_wrapped');

select set_config('request.jwt.claims', '{"sub":"a6000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table w as select public.season_wrapped(extract(year from current_date)::int) j;
-- A no ve lo personal de B.
create temp table w2 as select public.season_wrapped(extract(year from current_date)::int,
                                'b6000000-0000-0000-0000-000000000002') j;
set local role authenticated;
select ok(public.season_wrapped(extract(year from current_date)::int) is not null, 'miembro ejecuta season_wrapped');
reset role;

select is((select j->>'played' from w), '2', 'claves antiguas: jugados');
select is((select j->'reports'->>'goals' from w), '2', 'reports: goles');
select is((select j->'reports'->>'pen_scored' from w), '1', 'reports: penaltis marcados');
select is((select j->'reports'->>'red_hablar' from w), '1', 'reports: roja con motivo');
select is((select j->'reports'->>'assists_given' from w), '0', '0055: asistencia a goleador sin informe queda pendiente');
select is((select j->'reports'->>'assists_received' from w), '1', 'reports: asistencias recibidas');
select is((select j->'reports'->>'gk_matches' from w), '1', 'reports: partidos de portero');
select is((select j->'team_record' from w), '{"pj":3,"g":2,"e":0,"p":1,"gf":5,"gc":5}'::jsonb, 'team_record');
select is((select j->'best_streak' from w), '{"attendance":2,"wins":2}'::jsonb, 'best_streak');
select is((select j->'toughest_rival'->'worst'->>'opponent' from w), 'Alfa', 'peor rival');
select is((select j->'toughest_rival'->'best'->>'opponent' from w), 'Beta', 'mejor rival');
select is((select j->'coach' from w), '{"pj":1,"g":0,"e":0,"p":1}'::jsonb, 'coach');
select is((select j->>'spectator' from w), '0', 'spectator');
select is((select j->>'comments' from w), '1', 'comments: solo el número');
select is((select jsonb_path_query_array(j->'trophies', '$[*].key') from w), '["debutante"]'::jsonb, 'trophies: solo los de la temporada');
select ok((select not (j->'trophies'->0 ? 'descripcion') from w), 'trophies: sin descripción');
select is((select j->'season_awards'->'elegido' from w), '{"names":["T6 1"],"me":true}'::jsonb, 'El elegido: umbral respetado');
select is((select j->'season_awards'->'goat' from w), 'null'::jsonb, 'GOAT vacío (menos de 5 puntuados)');
select ok((select j::text !~ 'lesion|Bien' from w), 'sin motivos de ausencia ni textos de comentarios');

select ok((select j->'reports' = 'null' and j->'trophies' = 'null' and j->'comments' = 'null'
                  and j->'coach' = 'null' and j->'spectator' = 'null' and j->'best_streak'->'attendance' = 'null'::jsonb from w2),
          'miembro A no ve datos personales de B');

select * from finish();
rollback;
