begin;
create extension if not exists pgtap schema extensions;
select plan(53);

-- 0101 Gala. Temporada 902 certificada a mano; p1..p7 jugaron M1, p8 admin jugó, p9 sin participación.
delete from public.seasons;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (902, '2025/26', current_date - 300, current_date - 1);
insert into auth.users (id, email)
select ('a1010000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'ga' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1010000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1010000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'ga' || n, 'GA' || lpad((10 - n)::text, 2, '0'), '{MC}'::public.player_position[], 'x/a.png', true, n = 8
  from generate_series(1, 9) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1010000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1010000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create function pg_temp.vote(voter int, k text, target int) returns void language plpgsql as $$
begin perform pg_temp.as_user(voter); perform public.gala_vote(k, pg_temp.p(target)); end $$;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, voting_closes_at, created_by)
values ('c1010000-0000-0000-0000-000000000001', 1, current_date - 100, '00:00', 'R1', true, true, false, now() - interval '1 day', pg_temp.p(8));
insert into public.attendance (match_id, player_id, role)
select 'c1010000-0000-0000-0000-000000000001', pg_temp.p(n), 'played' from generate_series(1, 8) n;
insert into public.museum_certifications (season_id) values (902);
insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort)
values (902, 'bota_oro', 'auto', array[pg_temp.p(1)], array[pg_temp.p(1)], 3, 10);

-- 1 esquema y permisos
select columns_are('public', 'gala_votes', array['id', 'season_id', 'award_key', 'target_id'], 'gala_votes sin votante ni fecha');
select columns_are('public', 'gala_ballots', array['season_id', 'award_key', 'voter_id'], 'gala_ballots solo recibo');
select is((select count(*)::int from pg_constraint c where c.contype = 'f'
            and ((c.conrelid = 'public.gala_votes'::regclass and c.confrelid = 'public.gala_ballots'::regclass)
              or (c.conrelid = 'public.gala_ballots'::regclass and c.confrelid = 'public.gala_votes'::regclass))), 0, 'sin FK entre voto y recibo');
select ok(not has_table_privilege('authenticated', 'public.gala_votes', 'select'), 'gala_votes sin select');
select ok(not has_table_privilege('authenticated', 'public.gala_ballots', 'select'), 'gala_ballots sin select');
select ok(not has_table_privilege('authenticated', 'public.gala_sessions', 'select'), 'gala_sessions sin select');
select ok(not has_table_privilege('authenticated', 'public.gala_speeches', 'select'), 'gala_speeches sin select');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename in ('gala_votes', 'gala_ballots', 'gala_sessions', 'gala_speeches')), 0, 'sin políticas');
select ok((select bool_and(relrowsecurity) from pg_class where oid in ('public.gala_votes'::regclass, 'public.gala_ballots'::regclass,
           'public.gala_sessions'::regclass, 'public.gala_speeches'::regclass)), 'RLS activo');
select ok(not has_function_privilege('authenticated', 'public.gala_pool(int)', 'execute'), 'gala_pool interna');
select ok(not has_function_privilege('anon', 'public.gala_vote(text, uuid)', 'execute'), 'gala_vote sin anon');

-- 21 premios (0149)
select is(jsonb_array_length(public.gala_params()->'keys'), 21, '21 premios votados');
select is(jsonb_array_length(public.gala_params()->'shame'), 13, '13 de vergüenza');
select is((select array_agg(m[1] order by m[1]) from pg_constraint c, regexp_matches(pg_get_constraintdef(c.oid), '''([a-z_]+)''', 'g') m
            where c.conrelid = 'public.gala_votes'::regclass and c.conname = 'gala_votes_award_key_check'),
          (select array_agg(k order by k) from jsonb_array_elements_text(public.gala_params()->'keys') k), 'CHECK = gala_params');

-- 2 voto
select pg_temp.as_user(1);
select throws_ok($$select public.gala_vote('infravalorado', pg_temp.p(2))$$, 'La votación de la gala no está abierta.', 'sin gala programada');
select throws_ok($$select public.gala_session(902, 'schedule', now() - interval '1 hour', now() + interval '1 hour')$$, '42501', null, 'no admin: gala_session 42501');
select pg_temp.as_user(8);
select is(public.gala_session(902, 'schedule', now() - interval '1 hour', now() + interval '1 hour')->>'status', 'voting', 'programada y abierta');
select set_config('request.jwt.claims', '{"sub":"a1010000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select throws_ok($$select public.gala_vote('infravalorado', pg_temp.p(2))$$, '42501', null, 'no miembro: 42501');
select pg_temp.as_user(2);
select throws_ok($$select public.gala_vote('infravalorado', pg_temp.p(2))$$, 'No puedes votarte.', 'autovoto');
select throws_ok($$select public.gala_vote('infravalorado', pg_temp.p(9))$$, 'Ese jugador no es candidato.', 'objetivo no candidato');
select throws_ok($$select public.gala_vote('mvp', pg_temp.p(1))$$, 'Premio no válido.', 'clave no válida');
select lives_ok($$select public.gala_vote('infravalorado', pg_temp.p(1))$$, 'voto OK');
select throws_ok($$select public.gala_vote('infravalorado', pg_temp.p(3))$$, '23505', 'Ya votaste este premio.', 'voto definitivo: doble voto 23505');
select lives_ok($$select public.gala_vote('sacrificado', pg_temp.p(3))$$, 'otra clave OK');
select pg_temp.as_user(9);
select throws_ok($$select public.gala_vote('infravalorado', pg_temp.p(1))$$, '42501', null, 'sin participación no vota');
select ok((select (a->>'voted')::boolean from jsonb_array_elements((select public.gala_candidates()->'awards')) a where a->>'key' = 'infravalorado') is false,
          'gala_candidates: voted propio');
select pg_temp.as_user(2);
select ok(not exists (select 1 from jsonb_array_elements(public.gala_candidates()->'candidates') c where c->>'player_id' = pg_temp.p(2)::text),
          'gala_candidates sin el propio jugador');

-- 3 recuento: infravalorado 5 votos -> p1; capitán 4 -> desierto; compañero 3-3 -> compartido
select pg_temp.vote(v, 'infravalorado', 1) from generate_series(3, 6) v;
select pg_temp.vote(v, 'capitan_sin_brazalete', 1) from generate_series(2, 5) v;
select pg_temp.vote(v, 'companero_perfecto', case when v <= 5 then 1 else 2 end) from generate_series(3, 8) v;
select pg_temp.as_user(8);
select throws_ok($$select public.gala_session(902, 'close_votes')$$, 'La votación sigue abierta.', 'no cierra antes de plazo');
select public.gala_session(902, 'schedule', now() - interval '2 hours', now());
select is(public.gala_session(902, 'close_votes')->>'status', 'ready', 'votación cerrada');
-- 4 purga
select is((select count(*)::int from public.gala_votes), 0, 'votos borrados al cerrar');
select is((select count(*)::int from public.gala_ballots), 0, 'recibos borrados al cerrar');
select pg_temp.as_user(3);
select throws_ok($$select public.gala_vote('excusas', pg_temp.p(1))$$, 'La votación de la gala no está abierta.', 'voto tras el cierre falla');
create function pg_temp.r(k text) returns public.season_award_results language sql as $$
  select * from public.season_award_results where season_id = 902 and award_key = k $$;
select is((pg_temp.r('infravalorado')).winner_ids, array[pg_temp.p(1)], '5 votos: ganador');
select is((pg_temp.r('capitan_sin_brazalete')).winner_ids, '{}'::uuid[], '4 votos: desierto');
select is((pg_temp.r('capitan_sin_brazalete')).nominee_ids, '{}'::uuid[], 'desierto sin nominados');
select is((pg_temp.r('companero_perfecto')).winner_ids, array[pg_temp.p(1), pg_temp.p(2)], 'empate 3-3: compartido');
select is((select count(*)::int from public.season_award_results where source = 'vote' and metric is not null), 0, 'votados sin métrica');

-- 6 estado antes de revelar
select pg_temp.as_user(1);
select ok(not exists (select 1 from jsonb_array_elements(public.gala_state()->'items') i where i ? 'winners' or i ? 'deserted' or i ? 'metric'),
          'gala_state sin ganadores no revelados');
select is((select array_agg(n->>'display_name' order by o) from jsonb_array_elements(
             (select i->'nominees' from jsonb_array_elements(public.gala_state()->'items') i where i->>'key' = 'companero_perfecto')) with ordinality t(n, o)),
          null, 'nominados = ganadores (empate 3-3): ocultos');
select throws_ok($$select public.gala_reveal('infravalorado')$$, '42501', null, 'no admin: gala_reveal 42501');
select pg_temp.as_user(8);
select throws_ok($$select public.gala_reveal('infravalorado')$$, 'No hay ninguna gala en directo.', 'revelar exige gala en directo');
select public.gala_session(902, 'start');
select ok(public.gala_reveal('infravalorado')->'winners' @> jsonb_build_array(jsonb_build_object('player_id', pg_temp.p(1))), 'revela ganador');
create temp table t_rev as select revealed_at from public.season_award_results where season_id = 902 and award_key = 'infravalorado';
select public.gala_reveal('infravalorado');
select is((pg_temp.r('infravalorado')).revealed_at, (select revealed_at from t_rev), 'revelar dos veces no cambia revealed_at');
-- 7 discursos (antes de finish)
select pg_temp.as_user(1);
select throws_ok($$select public.gala_speech(902, 'companero_perfecto', 'Gracias')$$, 'Solo el ganador de un premio ya revelado puede escribir su discurso.', 'antes de revelar no hay discurso');
select throws_ok($$select public.gala_speech(902, 'infravalorado', repeat('x', 501))$$, 'El discurso admite como máximo 500 caracteres.', '> 500 falla');
select pg_temp.as_user(2);
select throws_ok($$select public.gala_speech(902, 'infravalorado', 'Hola')$$, 'Solo el ganador de un premio ya revelado puede escribir su discurso.', 'no ganador no escribe');
select pg_temp.as_user(8);
select is(public.gala_session(902, 'finish')->>'status', 'finished', 'gala terminada');
select is((select count(*)::int from public.season_award_results where season_id = 902 and revealed_at is null), 0, 'finish revela todo');
select pg_temp.as_user(1);
select public.gala_speech(902, 'infravalorado', '<b>Gracias</b>');
select pg_temp.as_user(8);
select public.gala_hide_speech(902, 'infravalorado', pg_temp.p(1), true);
select pg_temp.as_user(2);
select is((select i->'speeches' from jsonb_array_elements(public.gala_state()->'items') i where i->>'key' = 'infravalorado'), '[]'::jsonb, 'discurso oculto no sale');
select pg_temp.as_user(1);
select is((select i->'speeches'->0->>'hidden' from jsonb_array_elements(public.gala_state()->'items') i where i->>'key' = 'infravalorado'), 'true', 'su autor lo ve marcado hidden');
select is((select count(*)::int from public.season_award_results where season_id = 902 and source = 'vote' and pay <> 0), 0, 'votados sin dinero');
select is((select count(*)::int from public.season_award_results where season_id = 902 and source = 'vote' and shame), 13, 'vergüenza marcada');
-- 5 ninguna salida con recuentos
select ok((public.gala_state()::text || public.season_awards(902)::text) !~ '"(votes|count|ballots|n)":', 'sin claves de recuento');

select * from finish();
rollback;
