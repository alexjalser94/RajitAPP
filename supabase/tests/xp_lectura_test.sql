begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0159: lectura de XP. p1 lee lo suyo; p2 es el tercero que mira; p3 empata con p2.
select ok(not has_function_privilege('anon', f, 'execute') and has_function_privilege('authenticated', f, 'execute'), f || ' solo authenticated')
  from unnest(array['public.xp_profile(uuid)', 'public.xp_history(smallint, text, int, int)', 'public.xp_match(uuid)',
                    'public.xp_rankings(text, smallint)', 'public.xp_levels()', 'public.mark_xp_seen()']) f;
select ok(not has_function_privilege('authenticated', f, 'execute'), f || ' interna')
  from unnest(array['public.xp_totals(smallint)', 'public.xp_own_rows()']) f;
select ok((select bool_and(p.prosecdef and p.proconfig @> array['search_path=""']) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('xp_totals', 'xp_own_rows', 'xp_profile',
              'xp_history', 'xp_match', 'xp_rankings', 'xp_levels', 'mark_xp_seen')), 'definer y search_path vacío');

delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (991, '2001/02', '2001-01-01', '2002-06-30'), (992, '2003/04', current_date - 30, current_date + 30);
create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1590000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.mt(i int) returns uuid language sql immutable as $$ select ('c1590000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
insert into auth.users (id, email) select ('a1590000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x159' || i || '@rajitapp.vercel.app' from generate_series(1, 3) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1590000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x159_' || i, 'X159 ' || i, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 3) i;
insert into public.matches (id, opponent, played_on, voting_closes_at, published, finished)
select pg_temp.mt(i), 'Rival ' || i, d, now() - interval '5 days', true, true
  from (values (1, date '2001-02-01'), (2, current_date - 9)) v(i, d);
insert into public.attendance (match_id, player_id, role) select pg_temp.mt(1), pg_temp.pl(i), 'played' from generate_series(1, 3) i;
insert into public.attendance (match_id, player_id, role) values (pg_temp.mt(2), pg_temp.pl(1), 'played');
insert into public.match_reports (match_id, player_id, goals) values (pg_temp.mt(2), pg_temp.pl(1), 2);

create function pg_temp.login(i int) returns void language sql as $$
  select set_config('request.jwt.claims', '{"sub":"a1590000-0000-0000-0000-00000000000' || i || '","role":"authenticated"}', true) $$;
-- Todo lo público del jugador p1 tal como lo ve quien tenga la sesión.
create function pg_temp.visto() returns jsonb language sql as $$
  select jsonb_build_object('perfil', public.xp_profile(pg_temp.pl(1)),
    'niveles', (select jsonb_agg(to_jsonb(l)) from public.xp_levels() l where l.player_id = pg_temp.pl(1)),
    'rankings', (select jsonb_agg(to_jsonb(r) order by s) from unnest(array['history', 'season', 'prestige']) s,
                   lateral public.xp_rankings(s) r where r.player_id = pg_temp.pl(1))) $$;
grant execute on function pg_temp.pl(int), pg_temp.mt(int), pg_temp.login(int), pg_temp.visto() to authenticated;

delete from public.record_events where key is not null;

set local role authenticated;
select pg_temp.login(1);
create temp table yo as select public.xp_profile() j;
select is((select concat_ws(' ', j->>'total', j->>'season_xp', j->>'level', j->>'rank', j->>'next_rank', j->>'next_rank_level') from yo),
  '240 140 3 becario recogepelotas 5', 'perfil propio: saldo, nivel y siguiente rango');
select is((select j->'summary' from yo), '{"goles": 40, "participacion": 200}'::jsonb, 'resumen inicial por familia');
select is((select concat_ws(' ', j->'last_match'->>'opponent', j->'last_match'->>'xp', j->>'pending_votes') from yo), 'Rival 2 140 0', 'última jornada; nada pendiente');
select is((select count(*)::int from public.xp_history()), 3, 'historial propio');
select is((select string_agg(amount::text, ' ') from public.xp_history(p_family => 'goles')), '40', 'filtro por familia');
select is((select count(*)::int from public.xp_history(p_season => 991::smallint)), 1, 'filtro por temporada');
select is((select count(*)::int from public.xp_history(p_limit => 1, p_offset => 2)), 1, 'paginado');
select is((select sum(amount)::int from public.xp_match(pg_temp.mt(2))), 140, 'XP del partido');
select throws_ok('select * from public.xp_entries', '42501', null, 'libro sin lectura directa');
select public.mark_xp_seen();
select is((select concat_ws(' ', j->>'seen_xp', coalesce(j->>'summary', 'sin')) from public.xp_profile() j), '240 sin', 'visto: sin resumen');

-- Terceros: ni claves propias ni historial ajeno.
select pg_temp.login(2);
select ok(not public.xp_profile(pg_temp.pl(1)) ?| array['seen_xp', 'summary', 'last_match', 'pending_votes'], 'ajeno: solo lo público');
select is((select count(*)::int from public.xp_history()), 1, 'el historial es siempre el de la sesión');
select is((select count(*)::int from public.xp_match(pg_temp.mt(2))), 0, 'XP de partido ajena invisible');
select is((select count(distinct r.pos) || ' ' || min(r.xp) from public.xp_rankings('history') r
            where r.player_id in (pg_temp.pl(2), pg_temp.pl(3))), '1 100', 'empate: mismo puesto');
select is((select r.xp::int from public.xp_rankings('season') r where r.player_id = pg_temp.pl(1)), 140, 'clasificación de temporada');
select is((select r.pos from public.xp_rankings('prestige') r where r.player_id = pg_temp.pl(2)),
          (select r.pos from public.xp_rankings('prestige') r where r.player_id = pg_temp.pl(3)), 'prestigio: empate');
select throws_ok($$select * from public.xp_rankings('otra')$$, '22023', null, 'ámbito no válido');

-- D1: votar no cambia nada público.
create temp table antes as select pg_temp.visto() j;
reset role;
insert into public.ballots (match_id, voter_id) values (pg_temp.mt(2), pg_temp.pl(1));
update public.xp_state set at = '-infinity' where id;
set local role authenticated;
select pg_temp.login(1);
select is((select j->>'pending_votes' from public.xp_profile() j), '50', 'el votante ve su XP pendiente');
select pg_temp.login(2);
select is(pg_temp.visto(), (select j from antes), 'para los demás, ningún campo cambia al votar');

-- Trofeo en el historial: nombre, rareza y grado, sin condición.
reset role;
insert into public.xp_entries (player_id, key, rule, family, amount, trophy_key, grade)
select pg_temp.pl(1), 'trophy:constante:g1', 'xp_trophy', 'trofeos', 100, 'constante', 1;
set local role authenticated;
select pg_temp.login(1);
select ok((select r.label is not null and r.rarity is not null and r.grade = 1 from public.xp_history(p_family => 'trofeos') r), 'trofeo con nombre, rareza y grado');

reset role;
select set_config('request.jwt.claims', '', true);
set local role authenticated;
select throws_ok('select public.xp_profile()', '42501', 'sin permiso', 'sin sesión de miembro');
select is((select count(*)::int from public.xp_levels()), 0, 'sin sesión no hay niveles');

select * from finish();
rollback;
