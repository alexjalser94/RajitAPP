begin;
create extension if not exists pgtap schema extensions;
select plan(16);

-- 0084: filtro de notas extremas (>= 5 notas: cada nota acotada a mediana ± 2,5).
insert into auth.users (id, email)
select ('a8220000-0000-0000-0000-00000000000' || n)::uuid, 'fx' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8220000-0000-0000-0000-00000000000' || n)::uuid, ('a8220000-0000-0000-0000-00000000000' || n)::uuid,
       'fx' || n, 'FX' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 9) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c8220000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Filtro', true, true, 1, 0,
        now() - interval '1 minute', 'b8220000-0000-0000-0000-000000000001');
insert into public.ballots (match_id, voter_id)
select 'c8220000-0000-0000-0000-000000000001', ('b8220000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 5) n;

-- p1: 5,5,5,5,10 · p2: 5,5,5,5,0 · p3 (n=4): 5,5,5,10 · p4 (n par): 4,5,6,6,7,10
-- p5 sin extremos: 6,6,7,7,8 · p6: 5,6,6,6,6 · p7: 4,4,4,4,5 · p8 (n=2): 1,10 · p9 DT: 5,5,5,5,10
insert into public.ratings (match_id, target_id, kind, score)
select 'c8220000-0000-0000-0000-000000000001', ('b8220000-0000-0000-0000-00000000000' || t)::uuid,
       (case when t = 9 then 'coach' else 'player' end)::public.rating_kind, s
  from (values (1,5),(1,5),(1,5),(1,5),(1,10), (2,5),(2,5),(2,5),(2,5),(2,0),
               (3,5),(3,5),(3,5),(3,10), (4,4),(4,5),(4,6),(4,6),(4,7),(4,10),
               (5,6),(5,6),(5,7),(5,7),(5,8), (6,5),(6,6),(6,6),(6,6),(6,6),
               (7,4),(7,4),(7,4),(7,4),(7,5), (8,1),(8,10),
               (9,5),(9,5),(9,5),(9,5),(9,10)) v(t, s);
-- Dandy: empate p1 (cruda 6, filtrada 5,5) y p6 (5,8). Vaya día: empate p2 (cruda 4, filtrada 4,5) y p7 (4,2).
insert into public.award_votes (match_id, award, target_id)
values ('c8220000-0000-0000-0000-000000000001', 'dandy', 'b8220000-0000-0000-0000-000000000001'),
       ('c8220000-0000-0000-0000-000000000001', 'dandy', 'b8220000-0000-0000-0000-000000000006'),
       ('c8220000-0000-0000-0000-000000000001', 'vaya_dia', 'b8220000-0000-0000-0000-000000000002'),
       ('c8220000-0000-0000-0000-000000000001', 'vaya_dia', 'b8220000-0000-0000-0000-000000000007');

select set_config('request.jwt.claims', '{"sub":"a8220000-0000-0000-0000-000000000001","role":"authenticated"}', true);

create temp table res as select * from public.match_results_core('c8220000-0000-0000-0000-000000000001', false);
select is((select avg_score from res where target_id = 'b8220000-0000-0000-0000-000000000001'), 5.50, 'alta extrema acotada: 5,5');
select is((select avg_score from res where target_id = 'b8220000-0000-0000-0000-000000000002'), 4.50, 'baja extrema acotada: 4,5');
select is((select avg_score from res where target_id = 'b8220000-0000-0000-0000-000000000003'), 6.25, 'n = 4: media normal');
select is((select avg_score from res where target_id = 'b8220000-0000-0000-0000-000000000004'), 6.08, 'n par: mediana de las dos centrales (6)');
select is((select avg_score from res where target_id = 'b8220000-0000-0000-0000-000000000005'), 6.80, 'sin extremos: igual');
select is((select avg_score from res where target_id = 'b8220000-0000-0000-0000-000000000009'), 5.50, 'DT también filtrado');
select is((select n_ratings from res where target_id = 'b8220000-0000-0000-0000-000000000001'), 5::bigint, 'n_ratings cuenta todas');
select ok(not exists (select 1 from res where target_id = 'b8220000-0000-0000-0000-000000000008'), 'k = 3 respetado');

select is((select avg_score from public.match_results_core('c8220000-0000-0000-0000-000000000001', true)
            where target_id = 'b8220000-0000-0000-0000-000000000008'), 5.50, 'en vivo n < 5: media normal');

select is((select target_id from public.match_award_winners('c8220000-0000-0000-0000-000000000001', false) where award = 'dandy'),
          'b8220000-0000-0000-0000-000000000006'::uuid, 'Dandy con media filtrada');
select is((select target_id from public.match_award_winners('c8220000-0000-0000-0000-000000000001', false) where award = 'vaya_dia'),
          'b8220000-0000-0000-0000-000000000007'::uuid, 'ÑVP con media filtrada');

select is((select avg_score from public.stat_rows() where match_id = 'c8220000-0000-0000-0000-000000000001'
            and target_id = 'b8220000-0000-0000-0000-000000000001'), 5.50, 'stat_rows filtrada');
select is((select avg_score from public.season_rankings(extract(year from current_date - 1)::int)
            where player_id = 'b8220000-0000-0000-0000-000000000002'), 4.50, 'ranking filtrado');
select is(public.my_match_ratings('c8220000-0000-0000-0000-000000000001'), '{10,5,5,5,5}'::numeric[], 'my_match_ratings cruda');

select ok(not has_function_privilege('authenticated', 'public.target_scores(uuid)', 'execute'), 'target_scores interna (authenticated)');
select ok(not has_function_privilege('anon', 'public.target_scores(uuid)', 'execute'), 'target_scores interna (anon)');

select * from finish();
rollback;
