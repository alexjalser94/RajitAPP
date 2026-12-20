begin;
create extension if not exists pgtap with schema extensions;
select plan(24);

-- 0069: resumen, clasificación y comentarios en vivo (>= 3 recibos y recibo propio).
-- p1..p5 juegan M (abierta). Votan p1, p2, p3; p3 no comenta a p5 (p5: 3 notas, 2 comentarios).
insert into auth.users (id, email)
select ('a6900000-0000-0000-0000-00000000000' || n)::uuid, 'tz' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b6900000-0000-0000-0000-00000000000' || n)::uuid, ('a6900000-0000-0000-0000-00000000000' || n)::uuid,
       'tz' || n, 'TZ' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 5) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c6900000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'EnVivo', true, now() + interval '1 day',
   'b6900000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c6900000-0000-0000-0000-000000000001', ('b6900000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 5) n;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b6900000-0000-0000-0000-00000000000' || t, 'kind', 'player',
                                               'score', 7, 'comment', case when v = 3 and t = 5 then null else 'dice' || v || '_' || t end))
             from generate_series(1, 5) t where t <> v),
       jsonb_build_object('mvp', 'b6900000-0000-0000-0000-000000000004', 'dandy', 'b6900000-0000-0000-0000-000000000005',
                          'vaya_dia', 'b6900000-0000-0000-0000-00000000000' || case when v = 1 then 2 else 1 end)
  from generate_series(1, 3) v;
grant select on papeletas to authenticated;
create temp table res (k text primary key, j jsonb);
grant select, insert on res to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a6900000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c6900000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1))$$, 'vota p1');
select is(public.match_wrapped('c6900000-0000-0000-0000-000000000001'), null, '1 recibo: sin resumen');
select is((select count(*)::int from public.matches_with_summary() x where x = 'c6900000-0000-0000-0000-000000000001'), 0, '1 recibo: sin tarjeta de resumen');
select set_config('request.jwt.claims', '{"sub":"a6900000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c6900000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2))$$, 'vota p2');
select set_config('request.jwt.claims', '{"sub":"a6900000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c6900000-0000-0000-0000-000000000001', (select r from papeletas where n = 3), (select a from papeletas where n = 3))$$, 'vota p3');

-- Sin recibo propio (p4): nada.
select set_config('request.jwt.claims', '{"sub":"a6900000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.match_wrapped('c6900000-0000-0000-0000-000000000001'), null, 'sin recibo propio: sin resumen');
select is((select count(*)::int from public.matches_with_summary()), 0, 'sin recibo propio: sin tarjeta');
select is((select rated::int from public.season_rankings_live(extract(year from current_date - 1)::int)
            where player_id = 'b6900000-0000-0000-0000-000000000004'), 0, 'sin recibo propio: ranking sin el partido');
select is((select count(*)::int from public.match_comments('c6900000-0000-0000-0000-000000000001')), 0, 'sin recibo propio: sin comentarios');
select is(public.player_feedback('b6900000-0000-0000-0000-000000000004')->'comments', '[]'::jsonb, 'sin recibo propio: feedback vacío');

-- Con recibo propio (p1) y 3 recibos.
select set_config('request.jwt.claims', '{"sub":"a6900000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into res values ('w', public.match_wrapped('c6900000-0000-0000-0000-000000000001'));
select is((select j->>'live' from res where k = 'w'), 'true', 'resumen en vivo');
select is((select (e->>'avg_score')::numeric from res, jsonb_array_elements(j->'players') e
            where k = 'w' and e->>'name' = 'TZ4'), 7.0, 'TZ4 con 3 notas tiene media');
select is((select e->'avg_score' from res, jsonb_array_elements(j->'players') e
            where k = 'w' and e->>'name' = 'TZ1'), 'null'::jsonb, 'TZ1 con 2 notas sin media');
select is((select j->'awards'->'mvp'->0->>'name' from res where k = 'w'), 'TZ4', 'MVP provisional');
select ok((select j::text from res where k = 'w') not ilike '%dice%', 'resumen sin comentarios');
select is((select count(*)::int from public.matches_with_summary() x where x = 'c6900000-0000-0000-0000-000000000001'), 1, 'tarjeta de resumen');
select is((select rated::int from public.season_rankings_live(extract(year from current_date - 1)::int)
            where player_id = 'b6900000-0000-0000-0000-000000000004'), 1, 'ranking en vivo incluye el partido');
select is((select count(*)::int from public.season_rankings(extract(year from current_date - 1)::int) where rated > 0), 0,
          'season_rankings (final) no cambia');
select is((select count(*)::int from public.match_comments('c6900000-0000-0000-0000-000000000001') where target = 'TZ4'), 3,
          'TZ4: 3 comentarios visibles');
select is((select count(*)::int from public.match_comments('c6900000-0000-0000-0000-000000000001') where target in ('TZ1', 'TZ5')), 0,
          'menos de 3 notas o comentarios: ocultos');
select is(jsonb_array_length(public.player_feedback('b6900000-0000-0000-0000-000000000004')->'comments'), 3, 'feedback en vivo');

reset role;
select is((select count(*)::int from public.stat_rows()), 0, 'stat_rows (trofeos, mercado) no cambia');
update public.matches set voting_closes_at = now() - interval '1 second', finished = true
 where id = 'c6900000-0000-0000-0000-000000000001';
set local role authenticated;
select is(public.match_wrapped('c6900000-0000-0000-0000-000000000001')->>'live', 'false', 'cerrado: resumen final');
select is((select count(*)::int from public.match_comments('c6900000-0000-0000-0000-000000000001') where target = 'TZ5'), 2,
          'cerrado: como antes (k por notas)');

select * from finish();
rollback;
