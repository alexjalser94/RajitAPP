begin;
create extension if not exists pgtap schema extensions;
select plan(52);

-- 0092 Récords. p1..p3 jugadores, p4..p6 votantes. M1..M5 terminados y cerrados; M6 cancelado (no existe para el cálculo).
insert into auth.users (id, email)
select ('a9200000-0000-0000-0000-00000000000' || n)::uuid, 'rc' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9200000-0000-0000-0000-00000000000' || n)::uuid, ('a9200000-0000-0000-0000-00000000000' || n)::uuid,
       'rc' || n, 'RC' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;

select set_config('request.jwt.claims', '{"sub":"a9200000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.records_book(), '[]'::jsonb, 'sin partidos: libro vacío');

insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by) values
 ('c9200000-0000-0000-0000-000000000001', 1, current_date - 20, '00:00', 'R1', true, true, false, 3, 0, now() - interval '1 minute', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000002', 2, current_date - 15, '00:00', 'R2', true, true, false, 1, 2, now() - interval '1 minute', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000003', 3, current_date - 10, '00:00', 'R3', true, true, false, 4, 1, now() - interval '1 minute', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000004', 4, current_date - 5, '00:00', 'R4', true, true, false, 2, 0, now() - interval '1 minute', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000005', 5, current_date - 2, '00:00', 'R5', true, true, false, 0, 3, now() - interval '1 minute', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000006', 6, current_date - 1, '00:00', 'R6', true, false, true, 9, 0, now() - interval '1 minute', 'b9200000-0000-0000-0000-000000000001');
-- p1 juega M1-M6; p2 M1-M5 salvo M3 (ausente); p3 M1-M2
insert into public.attendance (match_id, player_id, role)
select ('c9200000-0000-0000-0000-00000000000' || i)::uuid, ('b9200000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 6) i, generate_series(1, 3) p
 where (p = 1) or (p = 2 and i <= 5 and i <> 3) or (p = 3 and i <= 2);
insert into public.ballots (match_id, voter_id)
select ('c9200000-0000-0000-0000-00000000000' || i)::uuid, ('b9200000-0000-0000-0000-00000000000' || v)::uuid
  from generate_series(1, 5) i, generate_series(4, 6) v;
-- informes: p1 goles 3,1,2,0,0 (+9 en el cancelado); p2 goles 3,1,-,1,1 (sin informe en M3); asistencias p2 M1=1, p3 M2=2, p1 M3=2, p2 M4=2
insert into public.match_reports (match_id, player_id, goals, assists) values
 ('c9200000-0000-0000-0000-000000000001', 'b9200000-0000-0000-0000-000000000001', 3, 0),
 ('c9200000-0000-0000-0000-000000000002', 'b9200000-0000-0000-0000-000000000001', 1, 0),
 ('c9200000-0000-0000-0000-000000000003', 'b9200000-0000-0000-0000-000000000001', 2, 2),
 ('c9200000-0000-0000-0000-000000000004', 'b9200000-0000-0000-0000-000000000001', 0, 0),
 ('c9200000-0000-0000-0000-000000000005', 'b9200000-0000-0000-0000-000000000001', 0, 0),
 ('c9200000-0000-0000-0000-000000000006', 'b9200000-0000-0000-0000-000000000001', 9, 0),
 ('c9200000-0000-0000-0000-000000000001', 'b9200000-0000-0000-0000-000000000002', 3, 1),
 ('c9200000-0000-0000-0000-000000000002', 'b9200000-0000-0000-0000-000000000002', 1, 0),
 ('c9200000-0000-0000-0000-000000000004', 'b9200000-0000-0000-0000-000000000002', 1, 2),
 ('c9200000-0000-0000-0000-000000000005', 'b9200000-0000-0000-0000-000000000002', 1, 0),
 ('c9200000-0000-0000-0000-000000000002', 'b9200000-0000-0000-0000-000000000003', 0, 2);
-- notas (5 valoraciones iguales por objetivo: mínimo de nota_max/min desde 0141): p1 6,9,8,4,8; p2 7,5,-,8,3; p3 6,2. Chapas: p2 M1 3 positivas, p3 M2 2 negativas
insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c9200000-0000-0000-0000-00000000000' || x.m)::uuid, ('b9200000-0000-0000-0000-00000000000' || x.p)::uuid, 'player', x.s,
       case when x.m = 1 and x.p = 2 then '{mago,muro,pulmon}'::text[] when x.m = 2 and x.p = 3 then '{escopeta,coladero}'::text[] else '{}'::text[] end
  from (values (1,1,6),(2,1,9),(3,1,8),(4,1,4),(5,1,8),(1,2,7),(2,2,5),(4,2,8),(5,2,3),(1,3,6),(2,3,2)) x(m, p, s),
       generate_series(1, 5) v;
insert into public.award_votes (match_id, award, target_id) values
 ('c9200000-0000-0000-0000-000000000001', 'mvp', 'b9200000-0000-0000-0000-000000000002'),
 ('c9200000-0000-0000-0000-000000000002', 'mvp', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000003', 'mvp', 'b9200000-0000-0000-0000-000000000001'),
 ('c9200000-0000-0000-0000-000000000005', 'vaya_dia', 'b9200000-0000-0000-0000-000000000002');

create temp table rb as select r from jsonb_array_elements(public.records_book()) r;
create function pg_temp.rec(k text) returns jsonb language sql as $$ select r from rb where r->>'key' = k $$;
create function pg_temp.owners(k text) returns text[] language sql as $$
  select coalesce(array_agg(distinct right(h->>'player_id', 1) order by right(h->>'player_id', 1)), '{}')
    from jsonb_array_elements(pg_temp.rec(k)->'holders') h $$;

-- Partido: empate = copropiedad
select is((pg_temp.rec('goles_partido')->>'value')::int, 3, 'goles en un partido');
select is(pg_temp.owners('goles_partido'), '{1,2}'::text[], 'empate a 3 goles: copropiedad de p1 y p2');
select is((pg_temp.rec('goles_partido')->>'times_broken')::int, 0, 'primera marca y empate: ninguna superación');
select is((pg_temp.rec('goles_partido')->>'dir'), 'max', 'sentido max');
-- Progresión: 1 -> 2 (bate) -> 2 (iguala, no bate) -> 2 (iguala)
select is((pg_temp.rec('asistencias_partido')->>'value')::int, 2, 'asistencias en un partido');
select is(pg_temp.owners('asistencias_partido'), '{1,2,3}'::text[], 'tres copropietarios del 2');
select is((pg_temp.rec('asistencias_partido')->>'times_broken')::int, 1, 'igualar no cuenta como batir: solo 1 -> 2');
select is((pg_temp.rec('ga_partido')->>'value')::int, 4, 'goles + asistencias');
select is(pg_temp.owners('ga_partido'), '{1,2}'::text[], 'G+A: p1 (M3) y p2 (M1) empatan');
select is((pg_temp.rec('nota_max')->>'value')::numeric, 9::numeric, 'mejor nota');
select is(pg_temp.owners('nota_max'), '{1}'::text[], 'dueño único de la mejor nota');
select is((pg_temp.rec('nota_max')->>'times_broken')::int, 1, 'mejor nota: batida una vez (7 -> 9)');
select is((pg_temp.rec('nota_min')->>'value')::numeric, 2::numeric, 'peor nota (sentido min)');
select is((pg_temp.rec('nota_min')->>'dir'), 'min', 'peor nota: dir min');
select is(pg_temp.owners('nota_min'), '{3}'::text[], 'peor nota de p3');
select is((pg_temp.rec('chapas_pos')->>'value')::int, 15, 'chapas positivas en un partido');
select is((pg_temp.rec('chapas_neg')->>'value')::int, 10, 'chapas negativas en un partido');
-- Acumulados (el cancelado no cuenta: p1 sería 15)
select is((pg_temp.rec('goles_total')->>'value')::int, 6, 'goles históricos sin el cancelado');
select is(pg_temp.owners('goles_total'), '{1,2}'::text[], 'goles históricos: copropiedad');
select is(pg_temp.owners('asistencias_total'), '{2}'::text[], 'asistencias históricas');
select is((pg_temp.rec('partidos_total')->>'value')::int, 5, 'partidos jugados sin el cancelado');
select is((pg_temp.rec('mvp_total')->>'value')::int, 2, 'MVP históricos');
select is((pg_temp.rec('nvp_total')->>'value')::int, 1, 'ÑVP históricos');
select is(pg_temp.rec('dandy_total'), null::jsonb, 'sin Dandy no hay récord (todos a 0)');
select is(pg_temp.rec('goles_partido')::text !~ 'c9200000-0000-0000-0000-000000000006', true, 'el cancelado no figura');
-- Rachas: una ausencia ni suma ni corta (dos seguidas sí: records_motor_test)
select is((pg_temp.rec('racha_goles')->>'value')::int, 4, 'racha marcando: p2 mantiene la racha pese a faltar a M3');
select is(pg_temp.owners('racha_goles'), '{2}'::text[], 'racha marcando de p2');
select is(pg_temp.owners('racha_victorias'), '{1}'::text[], 'victorias jugando: la ausencia de p2 no suma (si sumase empataría)');
select is((pg_temp.rec('racha_victorias')->>'value')::int, 2, 'racha de victorias jugando');
select is((pg_temp.rec('racha_nota_alta')->>'value')::int, 2, 'racha nota >= 8');
select is(pg_temp.owners('racha_nota_baja'), '{1,2,3}'::text[], 'racha nota < 5: tres copropietarios');
select is((pg_temp.rec('racha_mvp')->>'value')::int, 2, 'racha MVP');
-- Equipo
select is((pg_temp.rec('victoria_max')->>'value')::int, 3, 'mayor victoria');
select is(jsonb_array_length(pg_temp.rec('victoria_max')->'holders'), 2, 'victoria máxima empatada: dos partidos');
select is(pg_temp.rec('victoria_max')->'holders'->0->'player_id', 'null'::jsonb, 'equipo: sin jugador');
select is((pg_temp.rec('derrota_max')->>'value')::int, 3, 'mayor derrota');
select is((pg_temp.rec('goles_favor')->>'times_broken')::int, 1, 'goles a favor: 3 -> 4');
select is((pg_temp.rec('goles_contra')->>'value')::int, 3, 'goles en contra');
-- Forma
select is((pg_temp.rec('forma_max')->>'value')::numeric, (select round(max(f)) from public.form_series()), 'mejor forma (entera)');
-- Mercado sin extras: total = deportivo
select is((pg_temp.rec('mercado_subida')->>'value')::numeric, (pg_temp.rec('mercado_subida_sport')->>'value')::numeric, 'sin extras: subida total = deportiva');
select is((pg_temp.rec('mercado_max')->>'value')::numeric, (select max(value_after) from public.market_ledger(null)), 'valor máximo histórico');
select is((pg_temp.rec('mercado_min')->>'dir'), 'min', 'valor mínimo: dir min');
select is(pg_temp.rec('retos_ganados'), null::jsonb, 'sin retos no hay récord de retos');

-- Retos: p2 gana a p1 un reto de killers en M4 (+5 / -5 en el mercado)
-- 0090: los duelos con informe se resuelven pasado su plazo corto (voting_closes_at + 3 días).
update public.matches set voting_closes_at = now() - interval '4 days' where id = 'c9200000-0000-0000-0000-000000000004';
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status)
values ('c9200000-0000-0000-0000-000000000004', 'b9200000-0000-0000-0000-000000000001', 'b9200000-0000-0000-0000-000000000002', 'killers', 5, 'accepted');
delete from rb;
insert into rb select jsonb_array_elements(public.records_book());
select is(pg_temp.owners('retos_ganados'), '{2}'::text[], 'retos ganados');
select is((pg_temp.rec('retos_balance')->>'value')::numeric, 5::numeric, 'balance de retos');
select is((pg_temp.rec('mercado_caida')->>'value')::numeric, (select min(delta) from public.market_moves(null) where delta < 0), 'caída total incluye el reto');
select isnt((pg_temp.rec('mercado_caida')->>'value')::numeric, (pg_temp.rec('mercado_caida_sport')->>'value')::numeric, 'con extras: total != deportivo');
select is(pg_temp.owners('mercado_caida'), '{1}'::text[], 'la caída total es de p1 (perdió el reto)');

-- Permisos
select ok(not has_function_privilege('authenticated', 'public.records_params()', 'execute'), 'records_params interna');
select ok(has_function_privilege('authenticated', 'public.records_book()', 'execute')
      and not has_function_privilege('anon', 'public.records_book()', 'execute'), 'records_book: solo authenticated');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9200000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select throws_ok($$select public.records_book()$$, '42501', 'sin permiso', 'no miembro: sin permiso');

select * from finish();
rollback;
