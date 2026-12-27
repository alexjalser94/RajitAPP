begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0160: trofeos de progreso y cosméticos. El libro se escribe a mano: lo que se prueba es cómo se lee.
select is((select count(*)::int from public.trophies where sort between 379 and 397 and secret and not colon and not revocable
             and not negative and mode = 'unique' and xp_policy = 'PROGRESSION_ZERO'), 19, '19 trofeos de progreso');
select ok(not has_function_privilege('anon', f, 'execute') and has_function_privilege('authenticated', f, 'execute'), f || ' solo authenticated')
  from unnest(array['public.my_cosmetics()', 'public.set_cosmetics(text, text, text)', 'public.player_cosmetics()']) f;
select ok(not has_function_privilege('authenticated', f, 'execute'), f || ' interna')
  from unnest(array['public.trophy_status_xp(uuid)', 'public.cosmetics()', 'public.cosmetics_unlocked()']) f;
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('trophy_status_xp', 'cosmetics', 'cosmetics_unlocked',
              'my_cosmetics', 'set_cosmetics', 'player_cosmetics')), 'definer y search_path vacío');

create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1600000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
insert into auth.users (id, email) values ('a1600000-0000-0000-0000-000000000001', 'x160@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
values (pg_temp.pl(1), 'a1600000-0000-0000-0000-000000000001', 'x160_1', 'X160', '{MC}'::public.player_position[], 'x/a.png', true);
insert into public.matches (id, opponent, played_on, published, finished, voting_closes_at)
values ('c1600000-0000-0000-0000-000000000001', 'Rival', '2001-03-01', true, true, now());
create function pg_temp.won() returns text language sql as $$
  select coalesce(string_agg(v.key, ' ' order by v.key), '') from public.trophy_status_xp(pg_temp.pl(1)) v where v.ok $$;
create function pg_temp.has(k text) returns boolean language sql as $$
  select ok from public.trophy_status_xp(pg_temp.pl(1)) where key = k $$;
create function pg_temp.put(k text, n int, r text default 'xp_goal', m uuid default null, s int default null, d date default null)
returns void language sql as $$
  insert into public.xp_entries (player_id, key, rule, family, amount, match_id, season_id, effective_on)
  values (pg_temp.pl(1), k, r, k, n, m, s, d) $$;

select is(pg_temp.won(), '', 'sin XP no hay nada');
-- 499 en la jornada y 500 sin partido.
select pg_temp.put('a', 499, m => 'c1600000-0000-0000-0000-000000000001');
select pg_temp.put('imp', 500);
select ok(not pg_temp.has('xp_intensive'), '499 en una jornada y lo importado sin partido: no');
update public.xp_entries set amount = 500 where player_id = pg_temp.pl(1) and key = 'a';
select ok(pg_temp.has('xp_intensive'), '500 en una jornada');
-- 1.000 XP: nivel 9, sin fechas, no cuenta como Speedrunner.
select ok(pg_temp.has('xp_first_step') and not pg_temp.has('xp_not_new'), 'niveles por saldo');
select ok(not pg_temp.has('xp_speedrun'), 'sin fecha no hay Speedrunner');
update public.xp_entries set effective_on = '2001-03-01' where player_id = pg_temp.pl(1);
select ok(pg_temp.has('xp_speedrun'), '5 niveles en un mes');
delete from public.xp_entries where player_id = pg_temp.pl(1);
select pg_temp.put('s', 4999, s => 1);
select ok(not pg_temp.has('xp_addict'), '4.999 en la temporada');
select pg_temp.put('t', 1, s => 1);
select ok(pg_temp.has('xp_addict'), '5.000 en la temporada');
select pg_temp.put('w', 1000, r => 'xp_play');
select pg_temp.put('v', 2500, r => 'xp_vote');
select ok(pg_temp.has('xp_worker') and pg_temp.has('xp_voter') and not pg_temp.has('xp_multi'), 'partidos y votos; 4 familias');
select pg_temp.put('f' || i, 1) from generate_series(1, 6) i;
select ok(pg_temp.has('xp_multi'), '10 familias');

-- Cosméticos: con 9.706 XP, nivel 50.
select pg_temp.put('lvl', 1200);
select set_config('request.jwt.claims', '{"sub":"a1600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('request.jwt.claim.sub', 'a1600000-0000-0000-0000-000000000001', true);
select throws_ok($$ select public.set_cosmetics(p_frame => 'frame_ascension') $$, '22023', null, 'nivel no alcanzado');
select throws_ok($$ select public.set_cosmetics(p_frame => 'background_pitch') $$, '22023', null, 'tipo equivocado');
select lives_ok($$ select public.set_cosmetics('frame_gold', 'background_gold', 'title_terror') $$, 'lo desbloqueado');
select results_eq($$ select frame, background, title from public.player_cosmetics() where player_id = pg_temp.pl(1) $$,
  $$ values ('frame_gold', 'background_gold', 'El terror de la municipal') $$, 'los demás ven la elección');
select is((select count(*)::int from public.my_cosmetics() where selected), 3, 'tres elegidos');
-- Prestigio 1: nivel 1 del ciclo, pero todo sigue desbloqueado.
select pg_temp.put('p', 29304 - 9706);
select ok((select bool_and(unlocked) from public.my_cosmetics()), 'prestigiar conserva y abre los cosméticos');
select ok(pg_temp.has('xp_p1') and pg_temp.has('xp_100') and pg_temp.has('xp_first_step') and not pg_temp.has('xp_p2'), 'prestigio 1');

select * from finish();
rollback;
