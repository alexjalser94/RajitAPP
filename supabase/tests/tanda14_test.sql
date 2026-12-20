begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

-- 0071: match_live_results muestra el nombre actual del jugador, no el de la instantánea.
insert into auth.users (id, email)
select ('a7100000-0000-0000-0000-00000000000' || n)::uuid, 'nn' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b7100000-0000-0000-0000-00000000000' || n)::uuid, ('a7100000-0000-0000-0000-00000000000' || n)::uuid,
       'nn' || n, 'NN' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 3) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c7100000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Nombres', true, now() + interval '1 day',
   'b7100000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c7100000-0000-0000-0000-000000000001', ('b7100000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 3) n;
create temp table res (j jsonb);
grant select, insert, delete on res to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c7100000-0000-0000-0000-000000000001',
  '[{"target_id":"b7100000-0000-0000-0000-000000000002","kind":"player","score":7},
    {"target_id":"b7100000-0000-0000-0000-000000000003","kind":"player","score":6}]'::jsonb,
  '{"mvp":"b7100000-0000-0000-0000-000000000002","dandy":"b7100000-0000-0000-0000-000000000003","vaya_dia":"b7100000-0000-0000-0000-000000000003"}'::jsonb)$$, 'vota p1');

reset role;
update public.players set display_name = 'Renombrado' where id = 'b7100000-0000-0000-0000-000000000002';
select ok((select payload::text from public.match_live_snapshots where match_id = 'c7100000-0000-0000-0000-000000000001'
            order by ballots_count desc limit 1) like '%NN2%', 'la instantánea guarda el nombre antiguo');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into res select public.match_live_results('c7100000-0000-0000-0000-000000000001');
select is((select e->>'display_name' from res, jsonb_array_elements(j->'results') e
            where e->>'target_id' = 'b7100000-0000-0000-0000-000000000002'), 'Renombrado', 'en vivo: nombre actual');
select is((select array_agg(k order by k) from res, jsonb_object_keys(j) k), array['results', 'state'], 'live sin nº de recibos');
select set_config('request.jwt.claims', '{"sub":"a7100000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.match_live_results('c7100000-0000-0000-0000-000000000001'), '{"state":"needs_vote"}'::jsonb, 'no votante: needs_vote');

reset role;
update public.matches set voting_closes_at = now() - interval '1 second' where id = 'c7100000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7100000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.match_live_results('c7100000-0000-0000-0000-000000000001'), '{"state":"final"}'::jsonb, 'cerrada: final');

select * from finish();
rollback;
