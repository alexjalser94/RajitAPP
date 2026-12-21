begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

-- 0073: el mercado se mueve al cerrar el partido; las notas esperan al cierre de la votación.
-- p1..p4 juegan (todos votan → cerrado por 0072); p5 no viene (-3).
insert into auth.users (id, email)
select ('a7300000-0000-0000-0000-00000000000' || n)::uuid, 'tg' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b7300000-0000-0000-0000-00000000000' || n)::uuid, ('a7300000-0000-0000-0000-00000000000' || n)::uuid,
       'tg' || n, 'TG' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, now() - interval '30 days'
  from generate_series(1, 5) n;
insert into public.matches (id, played_on, kickoff, opponent, published, goals_for, goals_against, voting_closes_at, created_by) values
  ('c7300000-0000-0000-0000-000000000001', current_date - 1, '00:00', 'Mercado', true, 1, 1, now() + interval '1 day', 'b7300000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c7300000-0000-0000-0000-000000000001', ('b7300000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 4) n;

create temp table pv (n int primary key, r jsonb, a jsonb);
insert into pv select v,
  (select jsonb_agg(jsonb_build_object('target_id', 'b7300000-0000-0000-0000-00000000000' || t, 'kind', 'player', 'score', 8))
     from generate_series(1, 4) t where t <> v),
  (select jsonb_build_object('mvp', x, 'dandy', x, 'vaya_dia', x)
     from (select 'b7300000-0000-0000-0000-00000000000' || (v % 4 + 1) x) y)
  from generate_series(1, 4) v;
grant select on pv to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.set_match_report('c7300000-0000-0000-0000-000000000001', 1, 0, false);
select public.submit_ballot('c7300000-0000-0000-0000-000000000001', (select r from pv where n = 1), (select a from pv where n = 1));
select set_config('request.jwt.claims', '{"sub":"a7300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select public.submit_ballot('c7300000-0000-0000-0000-000000000001', (select r from pv where n = 2), (select a from pv where n = 2));
select set_config('request.jwt.claims', '{"sub":"a7300000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select public.submit_ballot('c7300000-0000-0000-0000-000000000001', (select r from pv where n = 3), (select a from pv where n = 3));
select set_config('request.jwt.claims', '{"sub":"a7300000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select public.submit_ballot('c7300000-0000-0000-0000-000000000001', (select r from pv where n = 4), (select a from pv where n = 4));
reset role;

select ok((select finished from public.matches where id = 'c7300000-0000-0000-0000-000000000001'), 'todos votaron: cerrado');
select is((select delta from public.market_moves() where player_id = 'b7300000-0000-0000-0000-000000000005'), -3.00::numeric, 'no vino: -3 al cerrar');
select is((select delta from public.market_moves() where player_id = 'b7300000-0000-0000-0000-000000000001'), 1.50::numeric, 'gol al cerrar, sin notas');
select ok(not exists (select 1 from public.market_moves() where avg_score is not null), 'sin notas con la votación abierta');

-- Informe tardío (amarilla) en el partido cerrado: cambia el valor.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_match_report('c7300000-0000-0000-0000-000000000001', 0, 1, false)$$, 'informe tardío');
reset role;
select is((select delta from public.market_moves() where player_id = 'b7300000-0000-0000-0000-000000000002'), -1.00::numeric, 'informe tardío cambia el valor');

-- Cierre de votación: se suman las notas (media 8 → +3).
update public.matches set voting_closes_at = now() - interval '1 minute' where id = 'c7300000-0000-0000-0000-000000000001';
select is((select avg_score from public.market_moves() where player_id = 'b7300000-0000-0000-0000-000000000005'), null, 'el ausente sin nota');
select ok((select count(*) from public.market_moves() where avg_score = 8) = 4, 'votación cerrada: notas sumadas');

select * from finish();
rollback;
