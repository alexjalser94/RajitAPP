begin;
create extension if not exists pgtap schema extensions;
select plan(16);

-- Fixtures: p1..p8 juegan M (terminado, votación abierta), u9 sin jugador. Votan p1..p3 (nota = n).
-- p1 solo recibe 2 valoraciones (de p2 y p3): por debajo del umbral.
insert into auth.users (id, email)
select ('a8000000-0000-0000-0000-00000000000' || n)::uuid, 'mw' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8000000-0000-0000-0000-00000000000' || n)::uuid, ('a8000000-0000-0000-0000-00000000000' || n)::uuid,
       'mw' || n, 'MW' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 8) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c8000000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Wrap', true, true, 2, 1,
        now() + interval '1 day', 'b8000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c8000000-0000-0000-0000-000000000001', ('b8000000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 8) n;
insert into public.match_reports (match_id, player_id, goals, yellow_cards)
values ('c8000000-0000-0000-0000-000000000001', 'b8000000-0000-0000-0000-000000000004', 2, 1);

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v,
       (select jsonb_agg(jsonb_build_object('target_id', 'b8000000-0000-0000-0000-00000000000' || t, 'kind', 'player',
                                            'score', v, 'comment', 'secreto' || v,
                                            'badges', case when t in (1, 4) then '["mago"]'::jsonb else '[]'::jsonb end))
          from generate_series(1, 8) t where t <> v),
       jsonb_build_object('mvp', 'b8000000-0000-0000-0000-000000000004',
                          'dandy', 'b8000000-0000-0000-0000-000000000005',
                          'vaya_dia', 'b8000000-0000-0000-0000-000000000006')
  from generate_series(1, 3) v;
grant select on papeletas to authenticated;
create temp table res (j jsonb);
grant select, insert on res to authenticated;

select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'match_wrapped'
            and p.prosecdef and p.proconfig @> array['search_path=""']), 1, 'security definer y search_path vacío');
select ok(not has_function_privilege('anon', 'public.match_wrapped(uuid)', 'execute'), 'anon no ejecuta');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select throws_ok($$select public.match_wrapped('c8000000-0000-0000-0000-000000000001')$$, '42501', null, 'no miembro: error');

select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c8000000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1))$$, 'vota p1');
select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c8000000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2))$$, 'vota p2');
select is(public.match_wrapped('c8000000-0000-0000-0000-000000000001'), null, 'votación abierta: null');

reset role;
update public.matches set voting_closes_at = now() - interval '1 second' where id = 'c8000000-0000-0000-0000-000000000001';
set local role authenticated;
select is(public.match_wrapped('c8000000-0000-0000-0000-000000000001'), null, 'cerrada con 2 recibos: null');

reset role;
update public.matches set voting_closes_at = now() + interval '1 day' where id = 'c8000000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c8000000-0000-0000-0000-000000000001', (select r from papeletas where n = 3), (select a from papeletas where n = 3))$$, 'vota p3');

reset role;
update public.matches set voting_closes_at = now() - interval '1 second', finished = false where id = 'c8000000-0000-0000-0000-000000000001';
set local role authenticated;
select is(public.match_wrapped('c8000000-0000-0000-0000-000000000001'), null, 'no terminado: null');

reset role;
update public.matches set finished = true where id = 'c8000000-0000-0000-0000-000000000001';
set local role authenticated;
insert into res select public.match_wrapped('c8000000-0000-0000-0000-000000000001');

select is((select j->'awards' from res),
          '{"mvp":[{"name":"MW4","player_id":"b8000000-0000-0000-0000-000000000004"}],"dandy":[{"name":"MW5","player_id":"b8000000-0000-0000-0000-000000000005"}],"vaya_dia":[{"name":"MW6","player_id":"b8000000-0000-0000-0000-000000000006"}]}'::jsonb,
          'premios');
select is((select jsonb_array_length(j->'players') from res), 8, 'los 8 que jugaron');
select is((select x - 'market' - 'avatar_path' - 'positions' from res, jsonb_array_elements(j->'players') x where x->>'name' = 'MW1'),
          '{"n":null,"name":"MW1","goals":0,"assists":0,"badges":[],"red_card":false,"avg_score":null,"player_id":"b8000000-0000-0000-0000-000000000001","yellow_cards":0}'::jsonb,
          'objetivo con 2 valoraciones: sin media ni chapas');
select is((select x - 'market' - 'avatar_path' - 'positions' from res, jsonb_array_elements(j->'players') x where x->>'name' = 'MW4'),
          '{"n":3,"name":"MW4","goals":2,"assists":0,"badges":[{"n":3,"key":"mago","emoji":"🪄","label":"Mago del balón"}],"red_card":false,"avg_score":2.00,"player_id":"b8000000-0000-0000-0000-000000000004","yellow_cards":1}'::jsonb,
          'MW4: media, chapas e informe');
select is((select x->'market' from res, jsonb_array_elements(j->'players') x where x->>'name' = 'MW4'),
          (select jsonb_build_object('value_after', mv.value, 'delta', mv.delta_last) from public.market_values(null) mv
            where mv.player_id = 'b8000000-0000-0000-0000-000000000004'),
          'valor de mercado coherente con market_values');
select is((select j->'players'->-1->>'name' from res), 'MW3', 'sin media al final (MW1-3 votantes, 2 valoraciones)');
select ok((select j::text !~* '(ballot|voter|recibo|comment|secreto|snapshot)' from res), 'sin recibos, votantes ni comentarios');

select * from finish();
rollback;
