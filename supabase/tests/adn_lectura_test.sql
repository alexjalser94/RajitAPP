begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0163: lectura del ADN y sus trofeos. Los cortes se escriben a mano: lo que se prueba es cómo se leen.
select is((select count(*)::int from public.trophies where sort between 398 and 411 and key like 'adn\_t\_%' and secret and not colon
             and not revocable and not negative and not private and mode = 'unique' and xp_policy = 'CIRCULAR_ZERO'), 14, '14 trofeos de ADN');
select ok(not has_function_privilege('anon', f, 'execute') and has_function_privilege('authenticated', f, 'execute'), f || ' solo authenticated')
  from unnest(array['public.adn_catalog()', 'public.player_adn(uuid)', 'public.team_adn(smallint)']) f;
select ok(not has_function_privilege('authenticated', 'public.trophy_status_adn(uuid)', 'execute'), 'gancho interno');

create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1630000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.pub(i int) returns uuid language sql immutable as $$ select ('c1630000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (983, '2002/03', current_date - 200, current_date + 100);
insert into auth.users (id, email)
select ('a1630000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x163_' || i || '@rajitapp.vercel.app' from generate_series(1, 10) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1630000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x163_' || i, 'X163', '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 10) i;
select set_config('request.jwt.claims', '{"sub":"a1630000-0000-0000-0000-000000000001","role":"authenticated"}', true);

create function pg_temp.corte(i int, silent boolean default false) returns void language sql as $$
  insert into public.adn_publications (id, season_id, seq, upto, version, silent) values (pg_temp.pub(i), 983, i, 3 * i + 3, 1, silent) $$;
create function pg_temp.st(i int, p int, a text, b text default null) returns void language sql as $$
  insert into public.adn_states (publication_id, player_id, state, primary_id, secondary_id, primary_score)
  values (pg_temp.pub(i), pg_temp.pl(p), case when a is null then 'evaluacion' else 'consolidado' end, a, b, 80.4) $$;
create function pg_temp.won(p int) returns text language sql as $$
  select coalesce(string_agg(substr(v.key, 7), ' ' order by v.key), '') from public.trophy_status_adn(pg_temp.pl(p)) v where v.ok $$;

-- Reconstruido: nada, ni siquiera con dos polos opuestos y un clon.
select pg_temp.corte(1, true);
select pg_temp.st(1, 1, 'adn_cone', 'adn_wall'), pg_temp.st(1, 2, 'adn_cone', 'adn_wall');
select is(pg_temp.won(1), '', 'lo silencioso no premia');

-- p1: cono -> asesino -> cono -> asesino -> cono -> asesino = 5 cambios. p3 sin secundario; p4 con un polo 0.
select pg_temp.corte(i) from generate_series(2, 6) i;
select pg_temp.st(i, 1, case when i % 2 = 0 then 'adn_killer' else 'adn_cone' end) from generate_series(2, 5) i;
select is(pg_temp.won(1), 'cert metamorphosis reverse', '4 cambios: aún no mutante');
select pg_temp.st(6, 1, 'adn_killer');
select pg_temp.st(2, 3, 'adn_wall'), pg_temp.st(2, 5, 'adn_wall');
select pg_temp.st(2, 4, 'adn_killer', 'adn_roller');
select is(pg_temp.won(1), 'cert metamorphosis mutant reverse', '5 cambios: mutante (A-B-A son dos)');
select is(pg_temp.won(3), 'cert', 'clonación sin secundario, no');
select is(pg_temp.won(4), 'cert', 'doble vida: el polo 0 no cuenta');
select pg_temp.st(3, 6, 'adn_killer', 'adn_cone'), pg_temp.st(3, 7, 'adn_killer', 'adn_cone');
select is(pg_temp.won(6), 'cert clone double', 'clon y polos opuestos');

-- Especie protegida: 5 cortes frescos, único, con 10 en plantilla y 70 % consolidado.
delete from public.adn_states where publication_id is not null;
select pg_temp.st(i, p, case p when 1 then 'adn_clock' when 8 then null when 9 then null when 10 then null else 'adn_wall' end)
  from generate_series(2, 6) i, generate_series(1, 10) p;
insert into public.adn_scores (publication_id, player_id, archetype, ok, obs, ev)
select pg_temp.pub(i), pg_temp.pl(1), 'adn_clock', true, i, '[]' from generate_series(2, 6) i;
select is(pg_temp.won(1), 'cert protected', 'protegida');
update public.adn_states set state = 'evaluacion', primary_id = null where publication_id = pg_temp.pub(4) and player_id = pg_temp.pl(2);
select is(pg_temp.won(1), 'cert', 'por debajo del 70 % no');

-- Lectura.
select is((select count(*)::int from public.adn_catalog()), 37, 'catálogo activo');
select is(public.player_adn(pg_temp.pl(1))->'current'->>'primary_id', 'adn_clock', 'principal vigente');
select is(public.player_adn(pg_temp.pl(1))->'current'->>'primary_score', '80', 'compatibilidad entera');
select is(jsonb_array_length(public.player_adn(pg_temp.pl(1))->'history'), 5, 'un punto por corte');
select is(public.team_adn()->>'classified', '7', 'clasificados');
select is(public.team_adn()->>'evaluating', '3', 'en evaluación');
select is(public.team_adn()->'archetypes'->>'adn_wall', '6', 'recuento');
select set_config('request.jwt.claims', '', true);
select is(public.player_adn(pg_temp.pl(1)), null, 'sin sesión de miembro, nada');

select * from finish();
rollback;
