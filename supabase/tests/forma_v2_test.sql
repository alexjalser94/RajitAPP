begin;
create extension if not exists pgtap with schema extensions;
select plan(26);

-- 0137 Forma v2: rodaje (I), base (B) y F. 11 partidos cerrados (M1..M11), M12 cancelado y M13 con la votación abierta.
delete from public.matches;
delete from public.seasons;
insert into auth.users (id, email)
select ('a9137000-0000-0000-0000-00000000000' || n)::uuid, 'fv' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9137000-0000-0000-0000-00000000000' || n)::uuid, ('a9137000-0000-0000-0000-00000000000' || n)::uuid,
       'fv' || n, 'FV' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 9) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9137000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c9137000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against,
                            voting_closes_at, created_by)
select pg_temp.m(i), i, current_date - (40 - i), '00:00', 'Fv' || i, true, i <> 12, i = 12, 1, 0,
       now() + case when i = 13 then interval '1 day' else interval '-1 minute' end, pg_temp.p(9)
  from generate_series(1, 13) i;
-- p1: falta M2-M7 y vuelve del todo. p2: recae. p3: solo M1 (10 ausencias). p4: alta tardía, debuta en M10.
-- p5: espectador o lesionado siempre (nunca juega). Nadie jugó M12/M13 salvo p1.
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(x.m), pg_temp.p(x.p), 'played'
  from (select 1 p, unnest('{1,8,9,10,11,12,13}'::int[]) m union all select 2, unnest('{1,8,11}'::int[])
        union all select 3, 1 union all select 4, 10) x;
insert into public.attendance (match_id, player_id, role) select pg_temp.m(i), pg_temp.p(5), 'injured_bench' from generate_series(1, 11) i;
-- Notas: p3 en M1 con 5 valoraciones de 7, Dandy y 3 chapas positivas (C = 60). p1 en M1 = 7 (3 valoraciones) y nunca más.
insert into public.ballots (match_id, voter_id) select pg_temp.m(1), pg_temp.p(v) from generate_series(5, 9) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(1), pg_temp.p(3), 'player', 7, case when v <= 3 then '{mago}'::text[] else '{}'::text[] end from generate_series(1, 5) v;
insert into public.ratings (match_id, target_id, kind, score) select pg_temp.m(1), pg_temp.p(1), 'player', 7 from generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id) values (pg_temp.m(1), 'dandy', pg_temp.p(3));

select set_config('request.jwt.claims', '{"sub":"a9137000-0000-0000-0000-000000000009","role":"authenticated"}', true);
create function pg_temp.pens(n int) returns text language sql as $$
  select string_agg(pen::text, ',' order by mo) from public.form_rust() where player_id = pg_temp.p(n) $$;

-- Rodaje
select is(pg_temp.pens(1), '0,2,4,7,10,13,16,11,6,1,0', 'seis ausencias = 16; vuelta 11, 6, 1, 0 (jugar sin nota recupera)');
select is(pg_temp.pens(2), '0,2,4,7,10,13,16,11,13,15,10', 'recaída: 16, 11, 13, 15, 10');
select is(pg_temp.pens(3), '0,2,4,7,10,13,16,19,22,25,25', 'diez ausencias: tope 25');
select is(pg_temp.pens(4), '0,2', 'alta tardía: nada antes de su primer partido');
select is(pg_temp.pens(5), null, 'sin jugar nunca y ficha de hoy: sin rodaje que perder');
select is((select count(*)::int from public.form_rust() where match_id in (pg_temp.m(12), pg_temp.m(13))), 0, 'cancelado y votación abierta: neutros');
update public.players set created_at = now() - interval '35 days' where id = pg_temp.p(5);
select is(pg_temp.pens(5), '2,4,7,10,13,16,19', 'banquillo lesionado no es jugar: cuenta desde el alta');

-- R, B y F
select is((select round(r, 2) from public.form_series() where player_id = pg_temp.p(3)), 74.25, 'R(7, Dandy, C 60) = 74,25');
select is((select b = r and k = 1 and f is null and f_now = r from public.form_series() where player_id = pg_temp.p(3)), true,
          'un partido: B = R, provisional y sin F consolidada');
create temp table pf as select * from public.player_form(null);
select is((select form || '/' || base || '/' || penalty || '/' || misses from pf where player_id = pg_temp.p(3)), '49/74/25/10', 'F = B - I');
select ok((select rusty and provisional and trend is null and delta_last = 0 from pf where player_id = pg_temp.p(3)), 'inactivo, provisional y sin tendencia');
select is((select form || '/' || penalty || '/' || misses || '/' || rusty from pf where player_id = pg_temp.p(1)), '70/0/0/false',
          'jugar sin nota conserva B y recupera el rodaje');
select is((select delta_last from pf where player_id = pg_temp.p(1)), 1, 'última jornada: recupera el último punto');
select ok((select form is null and base is null and n = 0 from pf where player_id = pg_temp.p(4)), 'sin notas: sin forma ni base');

-- Histórico
create temp table fh as select * from public.form_history(pg_temp.p(3));
select is((select count(*)::int from fh), 11, 'una fila por partido del equipo');
select is((select count(*)::int from fh where not played and r is null and score is null and b = 74), 10, 'ausencias: sin nota, con B conservada');
select is((select string_agg(f::text, ',' order by jornada) from fh), '74,72,70,67,64,61,58,55,52,49,49', 'F baja solo por el rodaje');

-- Nueva temporada: todo a cero
insert into public.seasons (label, starts_on, ends_on)
values ('2001/02', current_date - 60, current_date - 31), ('2002/03', current_date - 30, current_date + 200);
select is(pg_temp.pens(3), '0,2,4,7,10,13,16,19,22,2,4', 'el rodaje se reinicia por temporada');
select ok((select form is null and penalty = 4 from public.player_form(pg_temp.p(3))), 'la base no pasa de temporada');

-- Permisos y anonimato
select ok(not has_function_privilege('authenticated', 'public.form_rust()', 'execute')
      and not has_function_privilege('anon', 'public.form_rust()', 'execute')
      and not has_function_privilege('authenticated', 'public.form_timeline()', 'execute')
      and not has_function_privilege('anon', 'public.form_timeline()', 'execute')
      and not has_function_privilege('authenticated', 'public.form_series()', 'execute')
      and not has_function_privilege('authenticated', 'public.global_score(date, date)', 'execute')
      and not has_function_privilege('authenticated', 'public.contract_series(smallint)', 'execute')
      and not has_function_privilege('authenticated', 'public.form_params()', 'execute'), 'internas sin grant');
select ok(has_function_privilege('authenticated', 'public.form_history(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.form_history(uuid)', 'execute')
      and has_function_privilege('authenticated', 'public.team_form()', 'execute')
      and not has_function_privilege('anon', 'public.team_form()', 'execute')
      and not has_function_privilege('anon', 'public.player_form(uuid)', 'execute'), 'RPC solo para authenticated');
select ok(d !~ '(ratings|award_votes|month_votes|gala_votes|ballots|private\.|absence_reason)', 'sin tablas de voto ni motivos de ausencia')
  from (select string_agg(pg_get_functiondef(f::regprocedure), '') d
          from unnest(array['public.form_rust()', 'public.form_series()', 'public.form_timeline()', 'public.player_form(uuid)', 'public.form_history(uuid)']) f) x;
select ok(pg_get_function_result('public.player_form(uuid)'::regprocedure) !~ '(form_raw|ratings|n_ratings)', 'player_form sin decimales ni recuentos');
select ok(pg_get_function_result('public.form_history(uuid)'::regprocedure) ~ 'r integer, b integer', 'r y b publicados como enteros');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9137000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select is((select count(*)::int from public.player_form(null)), 0, 'no miembro: player_form vacío');
select is((select count(*)::int from public.form_history(pg_temp.p(3))), 0, 'no miembro: form_history vacío');

select * from finish();
rollback;
