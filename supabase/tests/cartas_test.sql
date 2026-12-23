begin;
create extension if not exists pgtap schema extensions;
select plan(22);

-- 0094 Cartas. p1 juega M1..M6 (M6 sin k: solo 2 notas); p2 sin partidos; p3 portero en todos; p4-p6 votan.
insert into auth.users (id, email)
select ('a9400000-0000-0000-0000-00000000000' || n)::uuid, 'ca' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9400000-0000-0000-0000-00000000000' || n)::uuid, ('a9400000-0000-0000-0000-00000000000' || n)::uuid,
       'ca' || n, 'CA' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c9400000-0000-0000-0000-00000000000' || i)::uuid, i, date '2026-10-01' + i, '00:00', 'Carta' || i, true, true, 2, 0,
       now() - interval '1 minute', 'b9400000-0000-0000-0000-000000000001'
  from generate_series(1, 6) i;
insert into public.attendance (match_id, player_id, role, goalkeeper)
select ('c9400000-0000-0000-0000-00000000000' || i)::uuid, ('b9400000-0000-0000-0000-00000000000' || p)::uuid, 'played', p = 3
  from generate_series(1, 6) i, (values (1), (3)) x(p);
insert into public.ballots (match_id, voter_id)
select ('c9400000-0000-0000-0000-00000000000' || i)::uuid, ('b9400000-0000-0000-0000-00000000000' || v)::uuid
  from generate_series(1, 6) i, generate_series(4, 6) v;
-- p1: 10 con killer+mago en M1-M5 (3 notas); M6 solo 2 notas (bajo k) con chapas que NO deben aparecer
insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c9400000-0000-0000-0000-00000000000' || i)::uuid, 'b9400000-0000-0000-0000-000000000001', 'player', 10,
       '{killer,mago}'::text[]
  from generate_series(1, 6) i, generate_series(4, 6) v where i < 6 or v < 6;
-- p3 (portero): 6 con manos_hierro
insert into public.ratings (match_id, target_id, kind, score, badges)
select ('c9400000-0000-0000-0000-00000000000' || i)::uuid, 'b9400000-0000-0000-0000-000000000003', 'player', 6, '{manos_hierro}'::text[]
  from generate_series(1, 6) i, generate_series(4, 6) v;
insert into public.award_votes (match_id, award, target_id)
select ('c9400000-0000-0000-0000-00000000000' || i)::uuid, 'mvp', 'b9400000-0000-0000-0000-000000000001' from generate_series(1, 6) i;

select set_config('request.jwt.claims', '{"sub":"a9400000-0000-0000-0000-000000000004","role":"authenticated"}', true);
create temp table cs as select * from public.card_series();
create temp table ed as select * from public.card_editions();
create temp table ml0 as select * from public.market_ledger(null);

-- badge_rows: solo agregados con k
select is((select n from public.badge_rows() where target_id = 'b9400000-0000-0000-0000-000000000001'
            and match_id = 'c9400000-0000-0000-0000-000000000001' and badge_key = 'killer'), 3, 'chapas agregadas por partido');
select ok(not exists (select 1 from public.badge_rows() where match_id = 'c9400000-0000-0000-0000-000000000006'
            and target_id = 'b9400000-0000-0000-0000-000000000001'), 'objetivo con < k valoraciones no aparece');
select ok(not exists (select 1 from public.badge_rows() b
            where (select count(*) from public.ratings r where r.match_id = b.match_id and r.target_id = b.target_id and r.kind = 'player')
                  < public.anon_threshold()), 'ninguna fila por debajo de k');

-- Escala y suavizado
select ok((select bool_and(overall between 0 and 99) from cs), 'media en [0,99]');
select ok((select bool_and((v::numeric) between 0 and 99) from cs, jsonb_each_text(cs.attrs) a(k, v)), 'atributos en [0,99]');
select is((select count(*)::int from cs where player_id = 'b9400000-0000-0000-0000-000000000001'), 5, 'M6 sin k no cuenta');
select ok((select overall from cs where player_id = 'b9400000-0000-0000-0000-000000000001' and ord = 5)
        > (select overall from cs where player_id = 'b9400000-0000-0000-0000-000000000001' and ord = 1), 'la media sube con buenas actuaciones');
select is((select (attrs->>'TIR')::numeric from cs where player_id = 'b9400000-0000-0000-0000-000000000001' and ord = 1),
          round(60 + 25.0 / 6, 1), 'TIR: señal acotada a +25 y suavizada n/(n+5)');
select ok((select 'DEF' = any(estimated) from cs where player_id = 'b9400000-0000-0000-0000-000000000001' and ord = 5), 'sin señales: estimado');
select is((select (attrs->>'DEF')::numeric from cs where player_id = 'b9400000-0000-0000-0000-000000000001' and ord = 5), 60.0, 'estimado se queda en 60');

-- Portero
select ok((select gk from cs where player_id = 'b9400000-0000-0000-0000-000000000003' and ord = 1), 'portero: carta de portero');
select ok((select attrs ? 'PAR' and not attrs ? 'TIR' from cs where player_id = 'b9400000-0000-0000-0000-000000000003' limit 1), 'portero: atributos propios');

-- RPC
select is((public.player_card('b9400000-0000-0000-0000-000000000002')->>'overall')::int, 60, 'sin datos: 60');
select ok((public.player_card('b9400000-0000-0000-0000-000000000002')->>'provisional')::boolean, 'sin datos: provisional');
select ok((public.player_card('b9400000-0000-0000-0000-000000000001')->>'provisional')::boolean = false, '5 partidos válidos: consolidada');
select is(jsonb_array_length(public.player_card('b9400000-0000-0000-0000-000000000001')->'history'), 5, 'evolución por jornada');

-- Ediciones
select is((select count(*)::int from ed where player_id = 'b9400000-0000-0000-0000-000000000001' and edition = 'mvp'), 5, 'una edición MVP por partido');
select is((select count(*)::int from ed), (select count(*)::int from (select distinct player_id, edition, match_id from ed) d), 'ediciones sin duplicar');
select ok(public.card_album('b9400000-0000-0000-0000-000000000001')->'pending' ? 'cono_oro', 'pendientes como siluetas');
select ok((select count(*) from public.market_ledger(null)) = (select count(*) from ml0)
      and not exists (select * from public.market_ledger(null) except select * from ml0), 'desbloquear cartas no cambia el mercado');

-- Permisos
select ok(not has_function_privilege('authenticated', 'public.badge_rows()', 'execute')
      and not has_function_privilege('authenticated', 'public.card_series()', 'execute')
      and not has_function_privilege('authenticated', 'public.card_editions()', 'execute')
      and not has_function_privilege('authenticated', 'public.card_params()', 'execute'), 'internas sin grant');
select ok(has_function_privilege('authenticated', 'public.player_card(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.player_card(uuid)', 'execute')
      and has_function_privilege('authenticated', 'public.card_album(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.card_album(uuid)', 'execute'), 'RPC solo authenticated');

select * from finish();
rollback;
