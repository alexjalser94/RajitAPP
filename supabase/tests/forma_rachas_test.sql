begin;
create extension if not exists pgtap with schema extensions;
select plan(28);

-- 0170 Rachas y rankings. 11 partidos cerrados (M1..M11) y M12 con la votación abierta.
-- p1 DEL (falta en M6), p2 DFC, p3 portero, p4 MC (M1..M5 y luego 6 ausencias; en M5 comparte portería con p3).
delete from public.matches;
delete from public.seasons;
insert into auth.users (id, email)
select ('a9990000-0000-0000-0000-00000000000' || n)::uuid, 'fr' || n || '@rajitapp.vercel.app' from generate_series(1, 7) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9990000-0000-0000-0000-00000000000' || n)::uuid, ('a9990000-0000-0000-0000-00000000000' || n)::uuid, 'fr' || n, 'FR' || n,
       array[case n when 1 then 'DEL' when 2 then 'DFC' when 3 then 'POR' else 'MC' end]::public.player_position[], 'x/a.png', true
  from generate_series(1, 7) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9990000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c9990000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, current_date - (40 - i), '00:00', 'Fr' || i, true, true, 3, case i when 1 then 1 when 5 then 2 else 0 end,
       now() + case when i = 12 then interval '1 day' else interval '-1 minute' end, pg_temp.p(7)
  from generate_series(1, 12) i;

create temp table sc (p int, notes numeric[]);
insert into sc values (1, '{4,4,4,4,4,null,5,5,6,7,8}'), (2, '{7,7,7,7,7,7,7,7,7,7,7,7}'),
                      (3, '{9,9,9,9,9,9,8,8,7,6,5}'), (4, '{10,10,10,10,10}');
-- Once fijado solo en M7..M10: p1 titular en M7 y suplente en M8..M10.
insert into public.attendance (match_id, player_id, role, starter, goalkeeper)
select pg_temp.m(x.i::int), pg_temp.p(sc.p), 'played', x.i between 7 and 10 and (sc.p <> 1 or x.i = 7), sc.p = 3 or (sc.p = 4 and x.i = 5)
  from sc cross join lateral unnest(sc.notes) with ordinality x(s, i) where x.s is not null;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 11) i, generate_series(5, 7) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(x.i::int), pg_temp.p(sc.p), 'player', x.s,
       case when v = 1 and sc.p = 1 and x.i >= 9 then '{desaparecido}' when v = 1 and sc.p = 2 and x.i = 11 then '{fundido}'
            when v = 1 and sc.p = 2 and x.i <= 10 then '{mantequilla}'
            when v = 1 and sc.p = 3 and x.i >= 10 then '{mantequilla}' else '{}' end::text[]
  from sc cross join lateral unnest(sc.notes) with ordinality x(s, i) cross join generate_series(1, 3) v
 where x.s is not null and x.i <= 11;
-- Informes: p1 sin informe en M9, gol en M7 y amarilla en M8. p2 marca 3 en M12 (votación abierta) y asiste desde M9.
insert into public.match_reports (match_id, player_id, goals, assists, yellow_cards)
select a.match_id, a.player_id,
       case when (a.player_id, a.match_id) in ((pg_temp.p(1), pg_temp.m(7)), (pg_temp.p(2), pg_temp.m(12))) then 1 else 0 end,
       case when a.player_id = pg_temp.p(2) and a.match_id >= pg_temp.m(9) then 1 else 0 end,
       case when (a.player_id, a.match_id) = (pg_temp.p(1), pg_temp.m(8)) then 1 else 0 end
  from public.attendance a where (a.player_id, a.match_id) <> (pg_temp.p(1), pg_temp.m(9));

select set_config('request.jwt.claims', '{"sub":"a9990000-0000-0000-0000-000000000007","role":"authenticated"}', true);
create temp table st as select player_id, streaks s from public.player_form(null);
create function pg_temp.s(n int, k text) returns int language sql as $$ select (s->>k)::int from st where player_id = pg_temp.p(n) $$;

-- Rachas
select is(pg_temp.s(1, 'improving'), 3, 'tres mejoras = cuatro notas; la igualdad rompe');
select is(pg_temp.s(3, 'worsening'), 3, 'tres empeoramientos');
select is(pg_temp.s(1, 'nogoal'), 3, 'DEL sin gol: el partido sin informe se omite y el gol rompe');
select is(pg_temp.s(1, 'noassist'), 9, 'sin asistencia: ni la ausencia ni el informe que falta cortan');
select ok((select not s ?| '{nogoal,noassist,clean,butter}' from st where player_id = pg_temp.p(2)), 'DFC: ni pólvora mojada, ni sequía, ni rachas de portero');
select ok((select not s ?| '{nogoal,noassist,goals}' from st where player_id = pg_temp.p(3)), 'portero: sin rachas de gol ni de asistencia ausente');
select is(pg_temp.s(1, 'nocard'), 2, 'sin tarjetas: corta la amarilla de M8');
select is(pg_temp.s(1, 'card'), 0, 'bomba de relojería: sin tarjeta en el último');
select is(pg_temp.s(1, 'ghost'), 3, 'Desaparecido en tres seguidos');
select is(pg_temp.s(2, 'flat'), 1, 'Fundido solo en el último');
select is(pg_temp.s(1, 'green'), 2, 'verde: una variación de 0 corta');
select is(pg_temp.s(2, 'green'), 11, 'verde: once seguidos');
select is(pg_temp.s(1, 'bench'), 3, 'banquillo: sin once fijado se omite; ser titular corta');
select is(pg_temp.s(3, 'clean'), 9, 'muralla: se omite el partido con dos porteros y goles encajados; M1 corta');
select is(pg_temp.s(3, 'butter'), 2, 'mantequilla: solo el portero');
select is(pg_temp.s(2, 'goals') || '/' || pg_temp.s(2, 'assists'), '0/3', 'el partido con la votación abierta no cuenta');
select is(pg_temp.s(4, 'ge8'), 5, 'las ausencias no cortan una racha de actuación');

-- Rankings
create temp table rk as select * from public.form_rankings();
create function pg_temp.r(p_key text) returns text language sql as $$
  select string_agg(pos || ':p' || right(player_id::text, 1), ' ' order by pos, player_id) from rk where key = p_key $$;
select is(pg_temp.r('calientes'), '1:p2 2:p1 3:p3', 'calientes: mayor forma; fuera el inactivo con dieces');
select is(pg_temp.r('congelador'), '1:p3 2:p1 3:p2', 'congelador: menor forma');
select is(coalesce(pg_temp.r('resucitados'), '-') || '/' || coalesce(pg_temp.r('titanic'), '-'), '1:p1/1:p3', 'tendencia: solo positivas y solo negativas');
select is(pg_temp.r('metronomo'), '1:p2 2:p1 2:p3', 'metrónomo: menor desviación, empate compartido');
select is((select string_agg(pos || ':' || value, ' ' order by pos) from rk where key = 'montana'), '1:1.17 1:1.17 3:0.00', 'montaña rusa: mayor desviación');
select is((select string_agg(key || ':' || value, ' ' order by key) from rk where key in ('milagro', 'impostor')), 'impostor:-2.20 milagro:2.20', 'brecha con el nivel habitual');
select is((select pos || '/' || value || '/' || right(player_id::text, 1) from rk where key = 'enchufado'), '1/5/3', 'eterno enchufado: racha más larga de F >= 75');
select is((select count(*)::int from rk where key = 'crisis' or player_id = pg_temp.p(4)), 0, 'sin crisis no hay fila y el inactivo no sale');

-- Permisos y anonimato
select ok(has_function_privilege('authenticated', 'public.form_rankings()', 'execute')
      and not has_function_privilege('anon', 'public.form_rankings()', 'execute')
      and has_function_privilege('authenticated', 'public.player_form(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.player_form(uuid)', 'execute'), 'solo authenticated');
select ok(d !~ '(ratings|award_votes|month_votes|gala_votes|ballots|private\.|absence_reason)', 'sin tablas de voto ni motivos de ausencia')
  from (select pg_get_functiondef('public.form_rankings()'::regprocedure) || pg_get_functiondef('public.player_form(uuid)'::regprocedure) d) x;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9990000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select is((select count(*)::int from public.form_rankings()), 0, 'no miembro: sin rankings');

select * from finish();
rollback;
