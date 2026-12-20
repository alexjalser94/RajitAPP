begin;
create extension if not exists pgtap schema extensions;
select plan(11);

-- p1..p4 juegan M (terminado, votación abierta); u9 sin jugador.
insert into auth.users (id, email)
select ('a9000000-0000-0000-0000-00000000000' || n)::uuid, 'wa' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9000000-0000-0000-0000-00000000000' || n)::uuid, ('a9000000-0000-0000-0000-00000000000' || n)::uuid,
       'wa' || n, 'WA' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
values ('c9000000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Disp', true, true, 1, 0,
        now() + interval '1 day', 'b9000000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c9000000-0000-0000-0000-000000000001', ('b9000000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 4) n;

create temp table papeletas (n int primary key, r jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b9000000-0000-0000-0000-00000000000' || t, 'kind', 'player', 'score', 7))
             from generate_series(1, 4) t where t <> v)
  from generate_series(1, 3) v;
grant select on papeletas to authenticated;

select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'matches_with_summary'
            and p.prosecdef and p.proconfig @> array['search_path=""']), 1, 'security definer y search_path vacío');
select ok(not has_function_privilege('anon', 'public.matches_with_summary()', 'execute'), 'anon no ejecuta');
select ok(has_function_privilege('authenticated', 'public.matches_with_summary()', 'execute'), 'authenticated ejecuta');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select throws_ok($$select public.matches_with_summary()$$, '42501', null, 'no miembro: error');

select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c9000000-0000-0000-0000-000000000001', (select r from papeletas where n = 1), '{"mvp":"b9000000-0000-0000-0000-000000000004","dandy":"b9000000-0000-0000-0000-000000000004","vaya_dia":"b9000000-0000-0000-0000-000000000004"}'::jsonb)$$, 'vota p1');
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c9000000-0000-0000-0000-000000000001', (select r from papeletas where n = 2), '{"mvp":"b9000000-0000-0000-0000-000000000004","dandy":"b9000000-0000-0000-0000-000000000004","vaya_dia":"b9000000-0000-0000-0000-000000000004"}'::jsonb)$$, 'vota p2');

reset role;
update public.matches set voting_closes_at = now() - interval '1 second' where id = 'c9000000-0000-0000-0000-000000000001';
set local role authenticated;
select ok('c9000000-0000-0000-0000-000000000001'::uuid not in (select public.matches_with_summary()), 'cerrada con 2 recibos: no aparece');

reset role;
update public.matches set voting_closes_at = now() + interval '1 day' where id = 'c9000000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select lives_ok($$select public.submit_ballot('c9000000-0000-0000-0000-000000000001', (select r from papeletas where n = 3), '{"mvp":"b9000000-0000-0000-0000-000000000004","dandy":"b9000000-0000-0000-0000-000000000004","vaya_dia":"b9000000-0000-0000-0000-000000000004"}'::jsonb)$$, 'vota p3');
select ok('c9000000-0000-0000-0000-000000000001'::uuid in (select public.matches_with_summary()), 'votación abierta con 3 recibos y recibo propio: aparece (0069)');

reset role;
update public.matches set voting_closes_at = now() - interval '1 second', finished = false where id = 'c9000000-0000-0000-0000-000000000001';
set local role authenticated;
select ok('c9000000-0000-0000-0000-000000000001'::uuid not in (select public.matches_with_summary()), 'no terminado: no aparece');

reset role;
update public.matches set finished = true where id = 'c9000000-0000-0000-0000-000000000001';
set local role authenticated;
select ok('c9000000-0000-0000-0000-000000000001'::uuid in (select public.matches_with_summary()), 'cerrada, >= 3 recibos y terminada: aparece');

select * from finish();
rollback;
