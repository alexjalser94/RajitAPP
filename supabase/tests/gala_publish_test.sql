begin;
create extension if not exists pgtap schema extensions;
select plan(15);

-- gala_session(..., 'publish'): sin gala, programa + cierra votos + termina en UNA llamada (misma transacción).
-- Votos insertados a mano (como si llegaran en plazo): infravalorado 5 -> p1; capitán 4 -> desierto; compañero 3-3 -> compartido.
delete from public.seasons;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (903, '2025/26', current_date - 300, current_date - 1);
insert into auth.users (id, email)
select ('a1030000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'gp' || n || '@rajitapp.vercel.app' from generate_series(1, 8) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1030000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1030000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'gp' || n, 'GP' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 8
  from generate_series(1, 8) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1030000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1030000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create function pg_temp.r(k text) returns public.season_award_results language sql as $$
  select * from public.season_award_results where season_id = 903 and award_key = k $$;
insert into public.museum_certifications (season_id) values (903);
insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort)
values (903, 'bota_oro', 'auto', array[pg_temp.p(1)], array[pg_temp.p(1)], 3, 10);
insert into public.gala_votes (season_id, award_key, target_id)
select 903, 'infravalorado', pg_temp.p(1) from generate_series(1, 5)
union all select 903, 'capitan_sin_brazalete', pg_temp.p(2) from generate_series(1, 4)
union all select 903, 'companero_perfecto', pg_temp.p(case when g <= 3 then 1 else 2 end) from generate_series(1, 6) g;
insert into public.gala_ballots (season_id, award_key, voter_id)
select 903, k, pg_temp.p(v) from unnest(array['infravalorado', 'capitan_sin_brazalete', 'companero_perfecto']) k, generate_series(2, 7) v;

select pg_temp.as_user(1);
select throws_ok($$select public.gala_session(903, 'publish')$$, '42501', null, 'publish: no admin 42501');
select pg_temp.as_user(8);
select is(public.gala_session(903, 'publish')->>'status', 'finished', 'publish deja la gala terminada');
select ok((select s.votes_closed_at is not null and s.started_at is not null and s.finished_at is not null
             and s.votes_open_at < s.votes_close_at from public.gala_sessions s where s.season_id = 903),
          'programada, votos cerrados, empezada y terminada');
select is((select count(*)::int from public.gala_votes where season_id = 903), 0, 'publish borra gala_votes');
select is((select count(*)::int from public.gala_ballots where season_id = 903), 0, 'publish borra gala_ballots');
select is((pg_temp.r('infravalorado')).winner_ids, array[pg_temp.p(1)], 'ganador con 5 votos');
select is((pg_temp.r('capitan_sin_brazalete')).winner_ids, '{}'::uuid[], '4 votos: desierto');
select is((pg_temp.r('companero_perfecto')).winner_ids, array[pg_temp.p(1), pg_temp.p(2)], 'empate en cabeza compartido');
select ok((select bool_and(source = 'vote' and metric is null) from public.season_award_results
            where season_id = 903 and award_key <> 'bota_oro'), 'premios de voto sin metric (sin recuentos)');
select is((select count(*)::int from public.season_award_results where season_id = 903 and revealed_at is null), 0,
          'todo revelado (también el automático)');
select is((select count(*)::int from public.season_award_results where season_id = 903 and source = 'vote'), 21, 'las 21 claves de voto');
select ok(not (public.gala_session(903, 'publish') ? 'votes'), 'salida sin recuentos');
-- Segunda publicación: no reprograma ni recuenta (votos cerrados), solo termina otra vez.
select is((pg_temp.r('infravalorado')).winner_ids, array[pg_temp.p(1)], 'republicar no recuenta');
select throws_ok($$select public.gala_session(903, 'close_votes')$$, 'La votación ya está cerrada.', 'close_votes tras publish falla');

-- 0150: la carrera certify/publish no cabe en una sola sesión; se fija el orden de bloqueos (gala, certificación, temporada).
select ok((select 0 < strpos(prosrc, 'from public.gala_sessions g where g.season_id = p_season for update')
              and strpos(prosrc, 'from public.gala_sessions g where g.season_id = p_season for update')
                  < strpos(prosrc, 'from public.museum_certifications c where c.season_id = p_season for update')
              and strpos(prosrc, 'from public.museum_certifications c where c.season_id = p_season for update')
                  < strpos(prosrc, 'from public.seasons s where s.id = p_season for update')
             from pg_proc where oid = 'public.certify_season(int)'::regprocedure), 'certify_season bloquea en el orden de publish');

select * from finish();
rollback;
