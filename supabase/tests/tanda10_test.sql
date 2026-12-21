begin;
create extension if not exists pgtap with schema extensions;
select plan(26);

-- 0067: equipo propio, comentarios <= 250, estado de votación, Tortuga, Capucha y al bus,
-- Trozo del mes, recuento de chapas y -3 € a quien no vino. p1 admin; p1..p4 juegan M; p5 no.
insert into auth.users (id, email)
select ('a6700000-0000-0000-0000-00000000000' || n)::uuid, 'td' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b6700000-0000-0000-0000-00000000000' || n)::uuid, ('a6700000-0000-0000-0000-00000000000' || n)::uuid,
       'td' || n, 'TD' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '30 days'
  from generate_series(1, 5) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c6700000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Goleada', true, now() + interval '1 day',
   'b6700000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c6700000-0000-0000-0000-000000000001', ('b6700000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 4) n;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b6700000-0000-0000-0000-00000000000' || t, 'kind', 'player', 'score', 5,
                                               'badges', case when t = 2 then '["tortuga"]'::jsonb else '[]'::jsonb end))
             from generate_series(1, 4) t where t <> v),
       jsonb_build_object('mvp', 'b6700000-0000-0000-0000-00000000000' || case when v = 2 then 3 else 2 end,
                          'dandy', 'b6700000-0000-0000-0000-00000000000' || case when v = 3 then 4 else 3 end,
                          'vaya_dia', 'b6700000-0000-0000-0000-00000000000' || case when v = 4 then 1 else 4 end)
  from generate_series(1, 4) v;
grant select on papeletas to authenticated;

select ok(exists (select 1 from public.badges where key = 'tortuga' and kind = 'negative' and emoji = '🐢'), 'chapa Tortuga negativa');
select is((select emoji from public.badges where key = 'vaya_dia_chapa'), '🗑️', 'Vaya día con bolsa de basura');
select ok(exists (select 1 from public.trophies where key = 'capucha_al_bus' and revocable and sort = 70), 'trofeo Capucha y al bus');
select ok(not has_table_privilege('authenticated', 'public.team_ratings', 'select'), 'team_ratings sin lectura directa');
select ok(not has_function_privilege('anon', 'public.match_vote_status(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.match_team(uuid)', 'execute'), 'nuevas RPC sin anon');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6700000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1), null, 10.5)$$,
  'P0001', 'nota de equipo invalida: 0 a 10 en pasos de 0.5', 'nota de equipo fuera de rango');
select throws_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1), null, 5, repeat('x', 251))$$,
  'P0001', 'comentario demasiado largo: máximo 250 caracteres', 'comentario de equipo > 250');
select throws_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001',
    (select jsonb_agg(e || jsonb_build_object('comment', repeat('y', 251))) from papeletas, jsonb_array_elements(r) e where n = 1),
    (select a from papeletas where n = 1))$$,
  'P0001', 'comentario demasiado largo: máximo 250 caracteres', 'comentario de jugador > 250');
select lives_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1), 4, 3, 'flojos')$$, 'vota p1 con equipo');
select is((select row(voted, total)::text from public.match_vote_status('c6700000-0000-0000-0000-000000000001')), '(1,4)', 'admin: 1 de 4');
select set_config('request.jwt.claims', '{"sub":"a6700000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select * from public.match_vote_status('c6700000-0000-0000-0000-000000000001')$$, '42501', 'solo administradores', 'no admin: sin estado');
select lives_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2), null, 4, repeat('z', 250))$$, 'vota p2 (250 caracteres)');
select set_config('request.jwt.claims', '{"sub":"a6700000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001', (select r from papeletas where n = 3), (select a from papeletas where n = 3), null, 5)$$, 'vota p3 solo nota');
select set_config('request.jwt.claims', '{"sub":"a6700000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c6700000-0000-0000-0000-000000000001', (select r from papeletas where n = 4), (select a from papeletas where n = 4))$$, 'vota p4 sin equipo (firma antigua)');
select is((select count(*) from public.match_team('c6700000-0000-0000-0000-000000000001')), 0::bigint, 'equipo oculto con votación abierta');
reset role;

-- Cierre: derrota 0-6 y terminado.
update public.matches set voting_closes_at = now() - interval '1 second', finished = true, goals_for = 0, goals_against = 6
 where id = 'c6700000-0000-0000-0000-000000000001';
-- Partido terminado sin alineación (como J1-J7 restaurados): no resta a nadie.
insert into public.matches (id, played_on, opponent, published, finished, voting_closes_at, created_by) values
  ('c6700000-0000-0000-0000-000000000002', current_date - 2, 'SinAlineacion', true, true, now() - interval '1 day', 'b6700000-0000-0000-0000-000000000001');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6700000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select avg_score from public.match_team('c6700000-0000-0000-0000-000000000001')), 4.00, 'media del equipo con k = 3');
select is((select cardinality(comments) from public.match_team('c6700000-0000-0000-0000-000000000001')), 2, 'dos comentarios del equipo');
select is((select (e->>'n')::int from jsonb_array_elements(public.player_feedback('b6700000-0000-0000-0000-000000000002')->'badges') e
            where e->>'key' = 'tortuga'), 3, 'feedback: Tortuga x3');
reset role;

select ok((select ok from public.trophy_status('b6700000-0000-0000-0000-000000000001', extract(year from current_date - 1)::int) where key = 'capucha_al_bus'), 'Capucha: jugó y perdió por 6');
select ok(not (select ok from public.trophy_status('b6700000-0000-0000-0000-000000000005', extract(year from current_date - 1)::int) where key = 'capucha_al_bus'), 'Capucha: no jugó');

select is((select delta from public.market_ledger() where player_id = 'b6700000-0000-0000-0000-000000000005'
            and match_id = 'c6700000-0000-0000-0000-000000000001'), -3.00, 'no vino: -3 €');
select is((select count(*) from public.market_ledger() where match_id = 'c6700000-0000-0000-0000-000000000001' and delta = -3
            and player_id between 'b6700000-0000-0000-0000-000000000001' and 'b6700000-0000-0000-0000-000000000004'), 0::bigint, 'quien jugó no pierde 3 €');
select is((select count(*) from public.market_ledger() where match_id = 'c6700000-0000-0000-0000-000000000002'), 0::bigint, 'sin alineación: sin efecto');

-- Suelo 0 (base 100, 0077): 33 partidos más sin p5 (100 - 3*34 = -2 -> 0).
insert into public.matches (id, played_on, opponent, published, finished, voting_closes_at, created_by)
select ('c6700000-0000-0000-0000-0000000001' || lpad(n::text, 2, '0'))::uuid, current_date - 2 - n % 20, 'S' || n, true, true, now() - interval '1 day', 'b6700000-0000-0000-0000-000000000001'
  from generate_series(1, 33) n;
insert into public.attendance (match_id, player_id, role)
select ('c6700000-0000-0000-0000-0000000001' || lpad(n::text, 2, '0'))::uuid, ('b6700000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 33) n, generate_series(1, 3) p;
insert into public.ballots (match_id, voter_id)
select ('c6700000-0000-0000-0000-0000000001' || lpad(n::text, 2, '0'))::uuid, ('b6700000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 33) n, generate_series(1, 3) p;
select set_config('request.jwt.claims', '{"sub":"a6700000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select value_after from public.market_ledger() where player_id = 'b6700000-0000-0000-0000-000000000005'
            order by played_on desc limit 1), 0.00, 'suelo 0');

-- Mes: dos categorías con recibo propio cada una.
insert into public.month_polls (month, closes_at) values (date_trunc('month', current_date)::date, now() + interval '1 day');
select lives_ok($$insert into public.month_ballots (month, voter_id, category) values
  (date_trunc('month', current_date)::date, 'b6700000-0000-0000-0000-000000000001', 'mejor'),
  (date_trunc('month', current_date)::date, 'b6700000-0000-0000-0000-000000000001', 'trozo')$$, 'un recibo por categoría');
set local role authenticated;
select throws_ok($$select public.submit_month_vote(date_trunc('month', current_date)::date, 'b6700000-0000-0000-0000-000000000002', 'otra')$$,
  'P0001', 'categoria invalida', 'categoría inválida');
reset role;

select * from finish();
rollback;
