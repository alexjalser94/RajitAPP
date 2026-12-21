begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 0087: trofeos de asistencia. 22 partidos de 2001 con alineación (temporada acabada).
delete from public.matches;
insert into auth.users (id, email)
select ('a8720000-0000-0000-0000-00000000000' || n)::uuid, 'as' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8720000-0000-0000-0000-00000000000' || n)::uuid, ('a8720000-0000-0000-0000-00000000000' || n)::uuid,
       'as' || n, 'AS' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 9) n;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8720000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       1, 0, now() - interval '1 day', 'b8720000-0000-0000-0000-000000000001'
  from generate_series(1, 22) n;
-- Quién juega cada partido. p1 titular siempre (todos los partidos tienen titulares).
-- p2 todos menos J20 · p3 J1-9 y J11-19 · p4 J1 y J7-22 (5 faltas) · p5 J1 y J6-22 (4 faltas)
-- p6 J1 y J4-22 · p7 J1 y J7-22 (espectador J2-6) · p8 J1 (espectador J2-7) · p9 J1 y J8-22 (espectador J6-7)
insert into public.attendance (match_id, player_id, role, starter)
select ('c8720000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8720000-0000-0000-0000-00000000000' || p)::uuid, 'played',
       p = 1 or (p = 6 and (n = 1 or n % 5 = 0))
  from generate_series(1, 22) n, generate_series(1, 9) p
 where case p when 1 then true when 2 then n <> 20 when 3 then n <= 19 and n <> 10
              when 4 then n = 1 or n >= 7 when 5 then n = 1 or n >= 6 when 6 then n = 1 or n >= 4
              when 7 then n = 1 or n >= 7 when 8 then n = 1 else n = 1 or n >= 8 end;
insert into public.match_signups (match_id, player_id, signup_role, status)
select ('c8720000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8720000-0000-0000-0000-00000000000' || v.p)::uuid,
       'spectator', 'attended'
  from (values (2,7),(3,7),(4,7),(5,7),(6,7), (2,8),(3,8),(4,8),(5,8),(6,8),(7,8), (6,9),(7,9)) v(m, p);
-- ÑVP: J7 p7 (tras 5 de grada), J8 p9 (tras solo 2).
insert into public.ballots (match_id, voter_id)
select ('c8720000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8720000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(7, 8) n, generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score)
select ('c8720000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, ('b8720000-0000-0000-0000-00000000000' || v.p)::uuid, 'player', 3
  from (values (7,7), (8,9)) v(m, p), generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id)
select ('c8720000-0000-0000-0000-' || lpad(v.m::text, 12, '0'))::uuid, 'vaya_dia', ('b8720000-0000-0000-0000-00000000000' || v.p)::uuid
  from (values (7,7), (8,9)) v(m, p), generate_series(1, 3);

select set_config('request.jwt.claims', '{"sub":"a8720000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 9) p(n),
       lateral public.trophy_status_v2(('b8720000-0000-0000-0000-00000000000' || p.n)::uuid) t;

select ok(public.season_over(), 'temporada acabada');
select ok((select ok from ts where n = 2 and key = 'funcionario_futbol'), 'funcionario: 19 seguidos');
select ok(not (select ok from ts where n = 3 and key = 'funcionario_futbol'), 'funcionario: 9 seguidos no');
select ok((select ok from ts where n = 1 and key = 'socio_fundador'), 'socio fundador: 22 seguidos');
select ok(not (select ok from ts where n = 2 and key = 'socio_fundador'), 'socio fundador: 19 seguidos no');
select ok((select ok from ts where n = 1 and key = 'matrimonio_perfecto'), 'matrimonio: todos los partidos');
select ok(not (select ok from ts where n = 2 and key = 'matrimonio_perfecto'), 'matrimonio: falta a uno no');
select ok((select ok from ts where n = 3 and key = 'jugador_de_temporada'), 'jugador de temporada: 3 faltas al final');
select ok(not (select ok from ts where n = 6 and key = 'jugador_de_temporada'), 'jugador de temporada: 2 faltas no');
select ok((select ok from ts where n = 4 and key = 'hijo_prodigo'), 'hijo pródigo: vuelve tras 5 faltas');
select ok(not (select ok from ts where n = 5 and key = 'hijo_prodigo'), 'hijo pródigo: 4 faltas no');
select ok(not (select ok from ts where n = 3 and key = 'hijo_prodigo'), 'hijo pródigo: faltas finales sin volver no');
select ok((select ok from ts where n = 8 and key = 'turista_deportivo'), 'turista: 6 de grada y 1 jugado');
select ok(not (select ok from ts where n = 7 and key = 'turista_deportivo'), 'turista: 5 de grada pero 17 jugados no');
select ok(not (select ok from ts where n = 9 and key = 'turista_deportivo'), 'turista: 2 de grada no');
select ok((select ok from ts where n = 7 and key = 'mejor_desde_grada'), 'mejor desde la grada: ÑVP tras 5 de grada');
select ok(not (select ok from ts where n = 9 and key = 'mejor_desde_grada'), 'mejor desde la grada: tras 2 no');
select ok((select ok from ts where n = 2 and key = 'eterno_suplente'), 'eterno suplente: siempre en el banquillo');
select ok(not (select ok from ts where n = 6 and key = 'eterno_suplente'), 'eterno suplente: 4 seguidos no');
select ok(not (select ok from ts where n = 1 and key = 'eterno_suplente'), 'eterno suplente: titular no');

select * from finish();
rollback;
