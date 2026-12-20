begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- 0056: en vivo sin mínimo. p1..p4 juegan M (abierta); el final sigue exigiendo k=3 y cierre.
insert into auth.users (id, email)
select ('a5600000-0000-0000-0000-00000000000' || n)::uuid, 'ln' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b5600000-0000-0000-0000-00000000000' || n)::uuid, ('a5600000-0000-0000-0000-00000000000' || n)::uuid,
       'ln' || n, 'LN' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 4) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c5600000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'SinMin', true, now() + interval '1 day',
   'b5600000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c5600000-0000-0000-0000-000000000001', ('b5600000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 4) n;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b5600000-0000-0000-0000-00000000000' || t, 'kind', 'player',
                                               'score', 6, 'comment', 'oculto' || v)) from generate_series(1, 4) t where t <> v),
       jsonb_build_object('mvp', 'b5600000-0000-0000-0000-00000000000' || case when v = 2 then 3 else 2 end,
                          'dandy', 'b5600000-0000-0000-0000-00000000000' || case when v = 3 then 4 else 3 end,
                          'vaya_dia', 'b5600000-0000-0000-0000-00000000000' || case when v = 4 then 1 else 4 end)
  from generate_series(1, 4) v;
grant select on papeletas to authenticated;
create temp table res (j jsonb);
grant select, insert on res to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a5600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.match_live_results('c5600000-0000-0000-0000-000000000001')->'results', null, 'sin recibo propio no hay datos');
select lives_ok($$select public.submit_ballot('c5600000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), (select a from papeletas where n = 1))$$, 'vota p1');
insert into res select public.match_live_results('c5600000-0000-0000-0000-000000000001');
select is((select j->>'state' from res), 'live', 'tras 1 voto: live');
select is((select (e->>'avg_score')::numeric from res, jsonb_array_elements(j->'results') e where e->>'display_name' = 'LN2'), 6.0, 'media con 1 voto');
-- 0070: los premios en vivo solo entre objetivos con >= anon_threshold() notas.
select ok(not ((select j->'results' from res) @> '[{"display_name":"LN2","awards":{"mvp":0}}]'), 'sin premio provisional con 1 voto (k para premios)');
select ok((select j::text from res) not ilike '%oculto%', 'sin comentarios en vivo');
select ok(not (select j from res) ?| array['total_ballots', 'published_ballots', 'needed'], 'sin total de recibos');
select set_config('request.jwt.claims', '{"sub":"a5600000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.match_live_results('c5600000-0000-0000-0000-000000000001'), '{"state":"needs_vote"}'::jsonb, 'no votante: needs_vote');
select lives_ok($$select public.submit_ballot('c5600000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), (select a from papeletas where n = 2))$$, 'vota p2');

reset role;
select is((select array_agg(ballots_count order by ballots_count) from public.match_live_snapshots
            where match_id = 'c5600000-0000-0000-0000-000000000001'), array[1, 2], 'una instantánea por voto');
select is((select count(*)::int from public.match_results_core('c5600000-0000-0000-0000-000000000001', false)), 0, 'final: abierta, nada');
update public.matches set voting_closes_at = now() - interval '1 second' where id = 'c5600000-0000-0000-0000-000000000001';
select is((select count(*)::int from public.match_results('c5600000-0000-0000-0000-000000000001')), 0, 'final cerrada con 2 votos: k=3 sigue');

select * from finish();
rollback;
