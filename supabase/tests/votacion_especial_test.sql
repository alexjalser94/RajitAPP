begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0165: trofeos de votación. Notas escritas a mano: umbrales, contador de «La voz del pueblo» y anonimato.
select is((select count(*)::int from public.trophies where sort between 429 and 432 and key like 'vot\_%' and secret and not colon and not private
             and not revocable and not negative and mode <> 'unique' and xp_policy = 'VOTING_MANIPULATION_ZERO'), 4, '4 trofeos');

-- Anonimato y permisos.
select ok(not has_function_privilege('anon', f, 'execute') and not has_function_privilege('authenticated', f, 'execute'), f || ' interna')
  from unnest(array['public.trophy_occ_votos(uuid)', 'public.trophy_status_votos(uuid)']) f;
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.proconfig @> array['search_path=""']
             and p.proname in ('trophy_occ_votos', 'trophy_status_votos')), 2, 'definer y search_path vacío');
select is(pg_get_function_result('public.trophy_occ_votos(uuid)'::regprocedure),
  'TABLE(player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)', 'ni votante, ni nota, ni contador');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'trophy\_%\_votos'
             and p.prosrc ~ 'ballots|comment|private\.|award_votes|month_votes|submit'), 0, 'solo lee ratings por objetivo');

create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1650000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.ma(i int) returns uuid language sql immutable as $$ select ('c1650000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', '2001-01-01', '2001-01-07'), (982, '2002/03', '2001-01-08', '2003-06-30');
insert into auth.users (id, email)
select ('a1650000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x165_' || i || '@rajitapp.vercel.app' from generate_series(1, 3) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1650000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x165_' || i, 'X165_' || i, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 3) i;

-- Partido i (día i) con 3 recibos; juegan los 3.
create function pg_temp.mk(i int, closes timestamptz default now() - interval '1 hour') returns void language sql as $$
  insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at, created_by)
  values (pg_temp.ma(i), date '2001-01-01' + i, '00:00', 'R165', true, true, closes, pg_temp.pl(1));
  insert into public.attendance (match_id, player_id, role) select pg_temp.ma(i), pg_temp.pl(p), 'played' from generate_series(1, 3) p;
  insert into public.ballots (match_id, voter_id) select pg_temp.ma(i), pg_temp.pl(p) from generate_series(1, 3) p $$;
create function pg_temp.rt(i int, p int, s numeric[], k public.rating_kind default 'player') returns void language sql as $$
  insert into public.ratings (match_id, target_id, kind, score) select pg_temp.ma(i), pg_temp.pl(p), k, u from unnest(s) u $$;
create function pg_temp.won(p int) returns text language sql as $$
  select coalesce(string_agg(substr(o.trophy_key, 5) || ':' || o.c, ' ' order by o.trophy_key), '')
    from (select trophy_key, count(*) c from public.trophy_occ_votos(pg_temp.pl(p)) group by trophy_key) o $$;
-- Lo que gana p1 con esas notas en un partido suelto.
create function pg_temp.con(s numeric[]) returns text language plpgsql as $$ declare r text; begin
  delete from public.ratings where match_id = pg_temp.ma(1);
  perform pg_temp.rt(1, 1, s);
  return pg_temp.won(1); end $$;
-- Resultado de una sola jornada para «La voz del pueblo»: con 4 puntos previos, cumplir la concede.
create function pg_temp.cumple(s numeric[]) returns boolean language plpgsql as $$ begin
  delete from public.ratings where match_id = pg_temp.ma(6);
  perform pg_temp.rt(6, 2, s);
  return pg_temp.won(2) like '%consenso:1%'; end $$;

select pg_temp.mk(1);
select is((select count(*)::int from public.trophy_occ_votos()), 0, 'sin sesión de miembro, nada');
select set_config('request.jwt.claims', '{"sub":"a1650000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Umbrales por nota.
select is(pg_temp.con('{7,3,3,3,3,3}'), 'baja:1 otro_partido:1', '7 frente a 3 = sí; varios treses, una sola «Era de esperar»');
select is(pg_temp.con(array[7, 3.5] || array_fill(3::numeric, array[49])), 'baja:1', '3,99 no');
select is(pg_temp.con('{2,7.5,7.5,7.5,7.5,7.5}'), 'baja:1 otro_partido:1', 'también por debajo');
select is(pg_temp.con('{10,10,4,4,4,4,4,4}'), 'alta:1 otro_partido:1', 'dos notas discrepantes = una obtención');
select is(pg_temp.con('{3.5,4,4,4,4,4}'), '', '3,5 no es «Era de esperar»');
select is(pg_temp.con('{9,6,6,6,6,6}'), 'alta:1', '9 y 3 puntos por encima = sí');
select is(pg_temp.con('{9,6.5,6,6,6,6}'), '', '9 y 2,9 por encima = no');
select is(pg_temp.con('{8.5,5,5,5,5,5}'), '', '8,5 no llega a 9');
select is(pg_temp.con('{10,1,1,1,1}'), '', '5 notas en total = no evaluable');
delete from public.ratings where match_id = pg_temp.ma(1);
select pg_temp.rt(1, 1, '{10,1,1,1,1,1}', 'coach');
select is(pg_temp.won(1), '', 'las notas de DT no cuentan');

-- La voz del pueblo: 4 partidos cumplidos y el quinto decide.
select pg_temp.mk(i) from generate_series(2, 6) i;
select pg_temp.rt(i, 2, '{6,6,6,6,6,6}') from generate_series(2, 5) i;
select is(pg_temp.won(2), '', '4 puntos aún no');
select ok(pg_temp.cumple('{4,4,4,4,4,4,4,7}'), 'error medio 0,75 exacto cumple');
select ok(not pg_temp.cumple('{4,4,4,4,4,4,4.5,4.5,5,7.5}'), 'error medio 0,7556 no, aunque el 90 % esté cerca');
select ok(pg_temp.cumple('{4,4,4,4,4,4,4,4,5.5,5.5}'), '80 % exacto a un punto cumple');
select ok(not pg_temp.cumple('{4,4,4,4,4,4,4,5.5,5.5,5.5}'), '70 % no, aunque el error medio sea 0,7');
select ok(not pg_temp.cumple('{6,6,6,6,6}'), '5 notas: no evaluable, sin cambio');

-- Tabla de S21 §8.2: sí sí sí sí no ausente sí sí no sí. La 1.ª llega en J8; cruza de temporada.
delete from public.matches where id is not null;
select pg_temp.mk(i) from generate_series(1, 18) i;
create function pg_temp.serie(p int, ini int, t text) returns void language sql as $$
  select pg_temp.rt((ini + o - 1)::int, p, case c when 's' then '{6,6,6,6,6,6}'::numeric[] when 'n' then '{4,4,4,8,8,8}' else '{6,6,6}' end)
    from string_to_table(t, null) with ordinality u(c, o) $$;
select pg_temp.serie(3, 1, 'ssssn-ssns');
select results_eq($$select occ_key, match_id, season_id::int, effective_on from public.trophy_occ_votos(pg_temp.pl(3))$$,
  $$values ('b1', pg_temp.ma(8), 982, date '2001-01-09')$$, 'J8 da la primera, y solo esa');
select pg_temp.serie(3, 11, 'sss');
select is(pg_temp.won(3), 'consenso:1', 'J10-J13 suman 4: aún una');
select pg_temp.serie(3, 14, 's');
select is(pg_temp.won(3), 'consenso:2', 'la 2.ª tras volver a contar desde 0');
select pg_temp.serie(1, 1, 'nnnsssss');
select results_eq($$select match_id from public.trophy_occ_votos(pg_temp.pl(1)) where trophy_key = 'vot_consenso'$$,
  $$values (pg_temp.ma(8))$$, 'suelo 0: los fallos previos no dejan deuda');

-- Nada en vivo. Lo que cierra tarde se añade al final: no deshace lo certificado.
select pg_temp.mk(0, now() + interval '1 day');
select pg_temp.rt(0, 3, '{10,10,10,-2,-2,-2}');
select is(pg_temp.won(3), 'consenso:2', 'votación abierta = nada');
update public.matches set voting_closes_at = now() - interval '1 minute' where id = pg_temp.ma(0);
select is(pg_temp.won(3), 'alta:1 baja:1 consenso:2 otro_partido:1', 'al cerrar cuenta y no anula lo anterior');
delete from public.ballots where match_id = pg_temp.ma(0) and voter_id = pg_temp.pl(3);
select is(pg_temp.won(3), 'consenso:2', 'con menos de 3 recibos, nada');

select results_eq('select * from public.trophy_occ_votos() order by 1, 2, 3',
  $$select o.* from generate_series(1, 3) p, lateral public.trophy_occ_votos(pg_temp.pl(p)) o order by 1, 2, 3$$, 'de una pasada = uno a uno');
select is_empty('select player_id, trophy_key, occ_key from public.trophy_occ_votos() group by 1, 2, 3 having count(*) > 1', 'claves únicas');

-- Concesión, idempotencia y vitrina ajena.
select public.trophies_sync(pg_temp.pl(3));
create temp table foto as select * from public.trophy_occurrences;
select public.trophies_sync(pg_temp.pl(3));
select set_eq('select * from public.trophy_occurrences', 'select * from foto', 'sincronizar dos veces no cambia nada');
select is((select n from public.trophy_showcase(pg_temp.pl(3)) where key = 'vot_consenso' and descripcion = ''), 2, 'a terceros, sin la condición');
select is((select count(*)::int from public.xp_expected() x where x::text like '%vot\_%'), 0, 'sin XP');

select * from finish();
rollback;
