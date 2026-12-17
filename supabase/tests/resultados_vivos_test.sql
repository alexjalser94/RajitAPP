begin;
create extension if not exists pgtap with schema extensions;
select plan(36);

-- Fixtures: p1..p8 juegan M (votación abierta), u9 sin jugador. Voter n pone nota n a todos.
insert into auth.users (id, email)
select ('a7000000-0000-0000-0000-00000000000' || n)::uuid, 'lv' || n || '@rajitapp.vercel.app'
  from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b7000000-0000-0000-0000-00000000000' || n)::uuid, ('a7000000-0000-0000-0000-00000000000' || n)::uuid,
       'lv' || n, 'LV' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 8) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c7000000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Vivo', true, now() + interval '1 day',
   'b7000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c7000000-0000-0000-0000-000000000001', ('b7000000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 8) n;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v,
       (select jsonb_agg(jsonb_build_object('target_id', 'b7000000-0000-0000-0000-00000000000' || t, 'kind', 'player',
                                            'score', v, 'comment', 'secreto' || v, 'badges', '[]'::jsonb))
          from generate_series(1, 8) t where t <> v),
       jsonb_build_object('mvp', 'b7000000-0000-0000-0000-00000000000' || case when v = 1 then 2 else 1 end,
                          'dandy', 'b7000000-0000-0000-0000-00000000000' || case when v = 2 then 3 else 2 end,
                          'vaya_dia', 'b7000000-0000-0000-0000-00000000000' || case when v = 3 then 4 else 3 end)
  from generate_series(1, 7) v;
grant select on papeletas to authenticated;
create temp table snaps (k text primary key, j jsonb);
grant select, insert on snaps to authenticated;

-- Permisos y esquema.
select ok(not has_table_privilege('authenticated', 'public.match_live_snapshots', 'select,insert,update,delete'), 'authenticated sin permisos en snapshots');
select ok(not has_table_privilege('anon', 'public.match_live_snapshots', 'select,insert,update,delete'), 'anon sin permisos en snapshots');
select is((select array_agg(attname::text order by attname::text) from pg_attribute
            where attrelid = 'public.match_live_snapshots'::regclass and attnum > 0 and not attisdropped),
          array['ballots_count', 'match_id', 'payload', 'taken_at'], 'snapshots sin columnas de autor');
select ok(not has_function_privilege('anon', 'public.match_live_results(uuid)', 'execute'), 'anon no ejecuta match_live_results');
select ok(has_function_privilege('authenticated', 'public.match_live_results(uuid)', 'execute'), 'authenticated ejecuta match_live_results');
select ok(not has_function_privilege('authenticated', 'public.match_results_core(uuid, boolean)', 'execute'), 'match_results_core es interna');
select ok(not has_function_privilege('authenticated', 'public.match_award_winners(uuid, boolean)', 'execute'), 'match_award_winners(live) es interna');
select is((select array_agg(distinct proname::text order by proname::text) from pg_proc where prosrc ilike '%match_live_snapshots%'),
          array['match_live_results', 'submit_ballot'], 'solo submit_ballot y match_live_results usan snapshots');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('match_live_results', 'match_results_core', 'submit_ballot')
            and p.prosecdef and p.proconfig @> array['search_path=""']), 3, 'security definer y search_path vacío');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000008","role":"authenticated"}', true);
select is(public.match_live_results('c7000000-0000-0000-0000-000000000001')->>'state', 'needs_vote', 'sin recibo: needs_vote');
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is(public.match_live_results('c7000000-0000-0000-0000-000000000001'), null, 'no miembro: null');
select throws_ok($$select * from public.match_live_snapshots$$, '42501', null, 'select directo a snapshots falla');

-- Votos 1 y 2.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1))$$, 'vota p1');
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2))$$, 'vota p2');
select is(public.match_live_results('c7000000-0000-0000-0000-000000000001'), '{"state":"waiting","needed":3}'::jsonb, '2 recibos: waiting');
select throws_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2))$$,
  '23505', 'ya votaste', 'repetir voto falla');

-- Voto 3: primera instantánea.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 3), (select a from papeletas where n = 3))$$, 'vota p3');
insert into snaps values ('3', public.match_live_results('c7000000-0000-0000-0000-000000000001'));
select is((select j->>'state' from snaps where k = '3'), 'live', '3 recibos: live');
select is((select (j->>'published_ballots')::int from snaps where k = '3'), 3, 'basado en 3 votos');
select ok(not (select j->'results' from snaps where k = '3') @> '[{"display_name":"LV1"}]', 'objetivo con 2 valoraciones omitido');
select is((select (e->>'avg_score')::numeric from snaps, jsonb_array_elements(j->'results') e where k = '3' and e->>'display_name' = 'LV8'), 2.00, 'media LV8 con 3 votos');
select ok((select j::text from snaps where k = '3') not ilike '%secreto%', 'sin comentarios en vivo');
select ok(not (select j from snaps where k = '3') ? 'total_ballots', 'no expone el total de recibos');
select ok(not (select j from snaps where k = '3') ? 'taken_at', 'sin taken_at');
select ok(not exists (select 1 from snaps, jsonb_array_elements(j->'results') e where k = '3' and e ? 'n_ratings'), 'sin n_ratings');
select ok(not exists (select 1 from snaps, jsonb_array_elements(j->'results') e where k = '3' and mod((e->>'avg_score')::numeric * 2, 1) <> 0), 'medias en pasos de 0,5');

-- Votos 4 y 5: la instantánea no cambia.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 4), (select a from papeletas where n = 4))$$, 'vota p4');
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 5), (select a from papeletas where n = 5))$$, 'vota p5');
select is(public.match_live_results('c7000000-0000-0000-0000-000000000001'), (select j from snaps where k = '3'), 'con 5 recibos sigue la de 3');

-- Votos 6 y 7.
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 6), (select a from papeletas where n = 6))$$, 'vota p6');
select is((public.match_live_results('c7000000-0000-0000-0000-000000000001')->>'published_ballots')::int, 6, '6 recibos: nueva instantánea');
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000007","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7000000-0000-0000-0000-000000000001', (select r from papeletas where n = 7), (select a from papeletas where n = 7))$$, 'vota p7');
select is((public.match_live_results('c7000000-0000-0000-0000-000000000001')->>'published_ballots')::int, 6, '7 recibos: sigue la de 6');

-- Cierre: estado final y match_results igual al cálculo en vivo con las mismas papeletas.
reset role;
update public.matches set voting_closes_at = now() - interval '1 second' where id = 'c7000000-0000-0000-0000-000000000001';
set local role authenticated;
select is(public.match_live_results('c7000000-0000-0000-0000-000000000001')->>'state', 'final', 'votación cerrada: final');
reset role;
select is((select jsonb_agg(to_jsonb(r)) from public.match_results('c7000000-0000-0000-0000-000000000001') r),
          (select jsonb_agg(to_jsonb(r)) from public.match_results_core('c7000000-0000-0000-0000-000000000001', true) r),
          'match_results final = agregado en vivo con las mismas papeletas');
select is((select avg_score from public.match_results('c7000000-0000-0000-0000-000000000001') where display_name = 'LV8'), 4.00, 'media final LV8');

select * from finish();
rollback;
