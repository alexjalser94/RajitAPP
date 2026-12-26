begin;
create extension if not exists pgtap with schema extensions;
select plan(27);

-- 0109 Reinicio por temporada. (i) Identidad: con una temporada, añadir otra FUTURA vacía no cambia nada.
-- (ii) Temporada 2 con un partido: valor, clasificación, Wrapped y forma arrancan de cero; lo viejo intacto.
delete from public.matches;
delete from public.seasons;
insert into public.seasons (label, starts_on, ends_on) values ('2025/26', '2025-08-01', '2026-06-30');
insert into auth.users (id, email)
select ('a1090000-0000-0000-0000-00000000000' || n)::uuid, 'rt' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b1090000-0000-0000-0000-00000000000' || n)::uuid, ('a1090000-0000-0000-0000-00000000000' || n)::uuid,
       'rt' || n, 'RT' || n, '{MC}', 'x/a.png', true
  from generate_series(1, 3) n;
insert into public.matches (id, jornada, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at, created_by)
values
  ('c1090000-0000-0000-0000-000000000001', 1, '2025-10-01', 'M1', 3, 0, true, true, now() - interval '1 day', 'b1090000-0000-0000-0000-000000000001'),
  ('c1090000-0000-0000-0000-000000000002', 2, '2025-10-08', 'M2', 1, 2, true, true, now() - interval '1 day', 'b1090000-0000-0000-0000-000000000001'),
  ('c1090000-0000-0000-0000-000000000003', 3, '2025-10-15', 'M3', 2, 2, true, true, now() - interval '1 day', 'b1090000-0000-0000-0000-000000000001'),
  ('c1090000-0000-0000-0000-000000000005', 5, '2026-05-01', 'M5', 0, 0, true, false, now() + interval '1 day', 'b1090000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select ('c1090000-0000-0000-0000-00000000000' || m)::uuid, ('b1090000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 3) m, generate_series(1, 3) p;
insert into public.ballots (match_id, voter_id)
select ('c1090000-0000-0000-0000-00000000000' || m)::uuid, ('b1090000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 3) m, generate_series(1, 3) p;
-- RT1 brilla, RT2 normal, RT3 se hunde.
insert into public.ratings (match_id, target_id, kind, score)
select ('c1090000-0000-0000-0000-00000000000' || m)::uuid, ('b1090000-0000-0000-0000-00000000000' || p)::uuid, 'player',
       case p when 1 then 10 when 2 then 6 else 0 end
  from generate_series(1, 3) m, generate_series(1, 3) p, generate_series(1, 3) v;
-- Reto aceptado aún pendiente en un partido viejo (M5).
insert into public.challenges (match_id, sender_id, receiver_id, modality, stake, status) values
  ('c1090000-0000-0000-0000-000000000005', 'b1090000-0000-0000-0000-000000000001', 'b1090000-0000-0000-0000-000000000002', 'paquetes', 10, 'accepted');

select set_config('request.jwt.claims', '{"sub":"a1090000-0000-0000-0000-000000000001","role":"authenticated"}', true);

create temp table q(k text, v jsonb);
create function pg_temp.snap(p_tag text) returns void language sql as $$
  insert into q select p_tag || t.k, t.v from (values
   ('mv', (select jsonb_agg(x order by x::text) from public.market_values(null) x)),
   ('ml', (select jsonb_agg(x order by x::text) from public.market_ledger(null) x)),
   ('mw', public.match_wrapped('c1090000-0000-0000-0000-000000000003')),
   ('r25', (select jsonb_agg(x order by x::text) from public.season_rankings(2025) x)),
   ('r26', (select jsonb_agg(x order by x::text) from public.season_rankings(2026) x)),
   ('rl', (select jsonb_agg(x order by x::text) from public.season_rankings_live(2026) x)),
   ('w25', public.season_wrapped(2025, 'b1090000-0000-0000-0000-000000000001')),
   ('w26', public.season_wrapped(2026, 'b1090000-0000-0000-0000-000000000002')),
   ('pf', (select jsonb_agg(x order by x::text) from public.player_form(null) x)),
   ('fs', (select jsonb_agg(x order by x::text) from public.form_series() x)),
   ('rb', to_jsonb(public.records_book())),
   ('t1', (select jsonb_agg(x order by x::text) from public.trophy_status_v2('b1090000-0000-0000-0000-000000000001') x)),
   ('t3', (select jsonb_agg(x order by x::text) from public.trophy_status_v2('b1090000-0000-0000-0000-000000000003') x)),
   ('cf', to_jsonb(public.challenge_free_value('b1090000-0000-0000-0000-000000000002', 'c1090000-0000-0000-0000-000000000003')))
  ) t(k, v)
$$;

-- (i) Identidad
select pg_temp.snap('a_');
select ok((select bool_and(v is not null) from q where k <> 'a_rl' and k <> 'a_rb'), 'snapshots con datos');
select is((select v from q where k = 'a_cf'),
          to_jsonb(public.challenge_value('b1090000-0000-0000-0000-000000000002') - 10), 'una temporada: el reto pendiente resta');
insert into public.seasons (label, starts_on, ends_on) values ('2099/00', '2099-08-01', '2100-06-30');
select pg_temp.snap('b_');
select is(b.v, a.v, 'identidad ' || substr(a.k, 3))
  from q a join q b on b.k = 'b_' || substr(a.k, 3) where a.k like 'a\_%' order by a.k;
delete from public.seasons where label = '2099/00';

-- (ii) Temporada 2 con un partido (RT1 y RT3).
insert into public.seasons (label, starts_on, ends_on) values ('2026/27', '2026-08-01', '2027-06-30');
insert into public.matches (id, jornada, played_on, opponent, goals_for, goals_against, published, finished, voting_closes_at, created_by)
values ('c1090000-0000-0000-0000-000000000004', 4, '2026-09-05', 'M4', 1, 0, true, true, now() - interval '1 day', 'b1090000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select 'c1090000-0000-0000-0000-000000000004', ('b1090000-0000-0000-0000-00000000000' || p)::uuid, 'played' from unnest(array[1, 3]) p;
insert into public.ballots (match_id, voter_id)
select 'c1090000-0000-0000-0000-000000000004', ('b1090000-0000-0000-0000-00000000000' || p)::uuid from generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score)
select 'c1090000-0000-0000-0000-000000000004', ('b1090000-0000-0000-0000-00000000000' || p)::uuid, 'player', case p when 1 then 10 else 0 end
  from unnest(array[1, 3]) p, generate_series(1, 3) v;

select is((select count(*)::int from public.market_ledger(null) l where l.match_id = 'c1090000-0000-0000-0000-000000000004'
             and l.value_after = greatest(0, 100 + l.delta)), 2, 'ledger: la temporada nueva arranca en 100 (suelo 0)');
select is((select value from public.market_values(null) where player_id = 'b1090000-0000-0000-0000-000000000002'), 100.00,
          'market_values: sin partidos en la temporada = 100');
select is((select value from public.market_values(null) where player_id = 'b1090000-0000-0000-0000-000000000001'),
          (select value_after::numeric(10,2) from public.market_ledger(null) where player_id = 'b1090000-0000-0000-0000-000000000001'
              and match_id = 'c1090000-0000-0000-0000-000000000004'), 'market_values: valor de la temporada nueva');
select is((select (e->'market'->>'delta')::numeric from jsonb_array_elements(public.match_wrapped('c1090000-0000-0000-0000-000000000004')->'players') e
            where e->>'player_id' = 'b1090000-0000-0000-0000-000000000001'),
          (select (value_after - 100)::numeric(10,2) from public.market_ledger(null) where player_id = 'b1090000-0000-0000-0000-000000000001'
              and match_id = 'c1090000-0000-0000-0000-000000000004'), 'match_wrapped: delta desde 100');
select is((select count(*)::int || '/' || sum(played)::int from public.season_rankings(2026)), '2/2', 'ranking: solo el partido nuevo');
select is(public.season_wrapped(2025, 'b1090000-0000-0000-0000-000000000001'), (select v from q where k = 'a_w25'), 'wrapped viejo intacto');
select is((select (w->>'played') || '/' || (w->>'rated') from public.season_wrapped(2026, 'b1090000-0000-0000-0000-000000000001') w), '1/1',
          'wrapped nuevo: solo el partido nuevo');
select is((select n || '/' || coalesce(form::text, 'null') from public.player_form('b1090000-0000-0000-0000-000000000001')), '1/90',
          'player_form: n = 1, forma provisional solo con el partido nuevo');
select is((select k || '/' || (b = r) from public.form_series() where player_id = 'b1090000-0000-0000-0000-000000000001'
            and match_id = 'c1090000-0000-0000-0000-000000000004'), '1/true', 'form_series: la ventana no cruza temporadas');
select is((select count(*)::int from (select * from public.trophy_status_v2('b1090000-0000-0000-0000-000000000001')
                                      union all select * from public.trophy_status_v2('b1090000-0000-0000-0000-000000000003')) t
            where t.ok and t.key in ('lehman_brothers', 'el_bitcoin', 'todo_a_cien')), 0, 'sin trofeos de mercado falsos en la frontera');
select is(public.challenge_free_value('b1090000-0000-0000-0000-000000000002', 'c1090000-0000-0000-0000-000000000004'), 100::numeric,
          'challenge_free_value: 100 y sin restar pendientes de la temporada vieja');

select * from finish();
rollback;
