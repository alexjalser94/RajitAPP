begin;
create extension if not exists pgtap schema extensions;
select plan(65);

-- 0153 Momentos. Temporada 921 (certificada más abajo) y 922 en curso. p1..p7 jugaron, p8 admin jugó, p9 sin participación.
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (921, '2024/25', current_date - 400, current_date - 60), (922, '2025/26', current_date - 50, current_date + 200),
 (923, '2026/27', current_date + 300, current_date + 500);
insert into auth.users (id, email)
select ('a1530000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'mo' || n || '@rajitapp.vercel.app' from generate_series(1, 9) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1530000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1530000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'mo' || n, 'MO' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 8 from generate_series(1, 9) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1530000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.g(n int) returns uuid language sql as $$ select ('c1530000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1530000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create function pg_temp.propose(n int, k text, t text) returns void language plpgsql as $$
begin perform pg_temp.as_user(n); perform public.moment_propose(921, k, t); end $$;
create function pg_temp.id(n int, k text) returns uuid language sql as $$
  select id from public.museum_moments where season_id = 921 and category = k and author_id = pg_temp.p(n) $$;
create function pg_temp.rev(n int, k text) returns uuid language sql as $$
  select rev from public.museum_moments where id = pg_temp.id(n, k) $$;
create function pg_temp.vote(voter int, author int, k text) returns void language plpgsql as $$
begin perform pg_temp.as_user(voter); perform public.moment_vote(pg_temp.id(author, k)); end $$;
create function pg_temp.cat(k text) returns jsonb language sql as $$
  select c from jsonb_array_elements(public.season_moments(921)->'categories') c where c->>'key' = k $$;
create function pg_temp.auto(k text) returns text language sql as $$
  select string_agg(a->>'opponent', ',' order by a->>'opponent') from jsonb_array_elements(public.season_moments(921)->'auto') a where a->>'key' = k $$;

-- 921: 5-0, 6-1 y 7-2 (empate a +5), 1-3 (-2), 2-2; sin publicar 9-0, cancelado. 922: 0-9.
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.g(n), n, current_date - 100 - n, '00:00'::time, 'R' || n, n <> 6, n <> 7, n = 7, gf, ga, now() - interval '1 day', pg_temp.p(8)
  from (values (1, 5, 0), (2, 6, 1), (3, 1, 3), (4, 2, 2), (5, 1, 0), (6, 9, 0), (7, 9, 0)) v(n, gf, ga)
union all select pg_temp.g(8), 1, current_date - 10, '00:00', 'R8', true, true, false, 0, 9, now() - interval '1 day', pg_temp.p(8);
insert into public.attendance (match_id, player_id, role) select pg_temp.g(1), pg_temp.p(n), 'played' from generate_series(1, 8) n;

-- esquema y permisos
select columns_are('public', 'museum_moment_votes', array['id', 'season_id', 'category', 'moment_id'], 'voto sin votante ni fecha');
select columns_are('public', 'museum_moment_ballots', array['season_id', 'category', 'voter_id'], 'recibo sin voto ni fecha');
select is((select column_default from information_schema.columns where table_name = 'museum_moment_votes' and column_name = 'id'), 'gen_random_uuid()', 'id de voto aleatorio');
select is((select count(*)::int from pg_constraint c where c.contype = 'f'
            and ((c.conrelid = 'public.museum_moment_votes'::regclass and c.confrelid = 'public.museum_moment_ballots'::regclass)
              or (c.conrelid = 'public.museum_moment_ballots'::regclass and c.confrelid = 'public.museum_moment_votes'::regclass))), 0, 'sin FK entre voto y recibo');
select ok(not has_table_privilege('authenticated', t, 'select, insert, update, delete') and not has_table_privilege('anon', t, 'select, insert, update, delete')
          and (select relrowsecurity from pg_class where oid = t::regclass)
          and not exists (select 1 from pg_policies where schemaname || '.' || tablename = t), t || ' cerrada')
  from unnest(array['public.museum_moments', 'public.museum_moment_polls', 'public.museum_moment_ballots', 'public.museum_moment_votes']) t;
select ok(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), f || ' interna')
  from unnest(array['public.museum_moment_params()', 'public.museum_moment_status(int)', 'public.museum_auto_moments(int)']) f;
select ok(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), f || ' solo miembros')
  from unnest(array['public.season_moments(int)', 'public.moment_propose(int, text, text, uuid, uuid[])', 'public.moment_moderate(uuid, boolean, uuid)',
                    'public.moment_vote(uuid)', 'public.moment_session(int, text, int)']) f;
select is((select array_agg(m[1] order by m[1]) from pg_constraint c, regexp_matches(pg_get_constraintdef(c.oid), '''([a-z_]+)''', 'g') m
            where c.conname = 'museum_moments_category_check'),
          (select array_agg(k order by k) from jsonb_array_elements_text(public.museum_moment_params()->'keys') k), 'CHECK = museum_moment_params');
select set_config('request.jwt.claims', '{"sub":"a1530000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select throws_ok('select public.season_moments(921)', '42501', null, 'no miembro: no lee');
select throws_ok($$select public.moment_propose(921, 'milagro', 'x')$$, '42501', null, 'no miembro: no propone');

-- automáticos
select pg_temp.as_user(1);
select is(pg_temp.auto('noche_magica'), 'R1,R2', 'Noche Mágica: mayor diferencia, empate compartido; ni ocultos ni cancelados');
select is(pg_temp.auto('tragedia'), 'R3', 'Tragedia: peor derrota de SU temporada');

-- propuestas
select throws_ok($$select public.moment_propose(921, 'meme_ano', 'x')$$, 'Categoría no válida.', 'categoría inactiva');
select throws_ok($$select public.moment_propose(923, 'milagro', 'x')$$, 'Esa temporada no admite propuestas.', 'temporada futura');
select throws_ok($$select public.moment_propose(921, 'milagro', repeat('x', 301))$$, 'El texto admite como máximo 300 caracteres.', '301 caracteres');
select throws_ok($$select public.moment_propose(921, 'milagro', 'x', pg_temp.g(8))$$, 'Ese partido no es de esta temporada.', 'partido de otra temporada');
select throws_ok($$select public.moment_propose(921, 'milagro', 'x', pg_temp.g(6))$$, 'Ese partido no es de esta temporada.', 'partido sin publicar: mismo error');
select throws_ok($$select public.moment_propose(921, 'milagro', 'x', null, array[gen_random_uuid()])$$, 'Protagonista no válido.', 'protagonista inexistente');
select throws_ok($$select public.moment_propose(921, 'milagro', 'x', null, (select array_agg(pg_temp.p(n)) from generate_series(1, 6) n))$$,
                 'Elige como máximo 5 protagonistas.', '6 protagonistas');
select lives_ok($$select public.moment_propose(921, 'milagro', E' \n<b>Paradón</b>\n ', pg_temp.g(1), array[pg_temp.p(2), pg_temp.p(2)])$$, 'propuesta OK');
select is(pg_temp.cat('milagro')->'moments'->0->>'body', '<b>Paradón</b>', 'texto recortado y literal (lo escapa la interfaz)');
select is(jsonb_array_length(pg_temp.cat('milagro')->'moments'->0->'players'), 1, 'protagonista repetido: una vez');
select is(pg_temp.cat('milagro')->'moments'->0->>'status', 'pending', 'su autor la ve pendiente');
select pg_temp.as_user(2);
select is(pg_temp.cat('milagro')->'moments', '[]'::jsonb, 'los demás no ven una pendiente');
select throws_ok($$select public.moment_moderate(pg_temp.id(1, 'milagro'), true, pg_temp.rev(1, 'milagro'))$$, '42501', null, 'moderar: solo admin');
select pg_temp.as_user(8);
select throws_ok($$select public.moment_moderate(pg_temp.id(1, 'milagro'), true, gen_random_uuid())$$, 'La propuesta ha cambiado. Vuelve a leerla.', 'revisión desconocida');
select throws_ok($$select public.moment_moderate(pg_temp.id(1, 'milagro'), true, null)$$, 'La propuesta ha cambiado. Vuelve a leerla.', 'aprobar exige la revisión');
-- El admin lee; el autor cambia solo el partido o solo los protagonistas.
create temp table leida as select (pg_temp.cat('milagro')->'moments'->0->>'rev')::uuid rev;
select pg_temp.as_user(1);
select ok(not (pg_temp.cat('milagro')->'moments'->0 ? 'rev'), 'la revisión solo la recibe el admin');
select public.moment_propose(921, 'milagro', '<b>Paradón</b>', pg_temp.g(2), array[pg_temp.p(2)]);
select pg_temp.as_user(8);
select throws_ok($$select public.moment_moderate(pg_temp.id(1, 'milagro'), true, (select rev from leida))$$, 'La propuesta ha cambiado. Vuelve a leerla.', 'cambiar solo el partido impide aprobar');
update leida set rev = pg_temp.rev(1, 'milagro');
select pg_temp.as_user(1);
select public.moment_propose(921, 'milagro', '<b>Paradón</b>', pg_temp.g(2), array[pg_temp.p(3)]);
select pg_temp.as_user(8);
select throws_ok($$select public.moment_moderate(pg_temp.id(1, 'milagro'), true, (select rev from leida))$$, 'La propuesta ha cambiado. Vuelve a leerla.', 'cambiar solo los protagonistas impide aprobar');
select public.moment_moderate(pg_temp.id(1, 'milagro'), true, (pg_temp.cat('milagro')->'moments'->0->>'rev')::uuid);
select pg_temp.as_user(2);
select is(pg_temp.cat('milagro')->'moments'->0->>'author', 'MO1', 'aprobada: visible y con autor');
select ok(not (pg_temp.cat('milagro')->'moments'->0 ?| array['status', 'winner']), 'sin estado ni ganador para los demás');
select pg_temp.propose(1, 'milagro', 'Paradón en el 90');
select is((select status from public.museum_moments where id = pg_temp.id(1, 'milagro')), 'pending', 'editar vuelve a pendiente');
select is((select count(*)::int from public.museum_moments), 1, 'una por persona y categoría');
select pg_temp.propose(1, 'atraco', 'x');
select pg_temp.propose(1, 'atraco', E' \n ');
select is(pg_temp.id(1, 'atraco'), null, 'texto vacío: retirada');

-- 2 candidatas en milagro, frase y atraco (p1, p2), 4 en fallo; una rechazada
select pg_temp.propose(n, k, 'texto') from unnest(array[1, 2]) n, unnest(array['milagro', 'frase_ano', 'atraco']) k;
select pg_temp.propose(n, 'fallo_ano', 'texto') from generate_series(1, 4) n;
select pg_temp.propose(3, 'milagro', 'ofensivo');
select pg_temp.as_user(1);
select throws_ok($$select public.moment_vote(pg_temp.id(2, 'milagro'))$$, 'Ese momento no es candidato.', 'pendiente: no votable');
select throws_ok($$select public.moment_session(921, 'open')$$, '42501', null, 'abrir: solo admin');
select pg_temp.as_user(8);
select throws_ok($$select public.moment_session(921, 'open')$$, 'Certifica antes la temporada.', 'sin certificar no se vota');
insert into public.museum_certifications (season_id) values (921);
select throws_ok($$select public.moment_session(921, 'open')$$, 'Quedan propuestas por moderar.', 'con pendientes no se abre');
select public.moment_moderate(id, body <> 'ofensivo', rev) from public.museum_moments;
select is(public.moment_session(921, 'open'), 'voting', 'abierta');

-- votación
select throws_ok($$select public.moment_moderate(pg_temp.id(3, 'milagro'), true, pg_temp.rev(3, 'milagro'))$$, 'No se puede aprobar con la votación en curso.', 'candidatas congeladas');
select throws_ok($$select public.moment_session(921, 'close')$$, 'La votación sigue abierta.', 'no cierra antes de plazo');
select throws_ok($$select pg_temp.propose(1, 'milagro', 'cambio')$$, 'El plazo de propuestas ya ha terminado.', 'texto congelado');
select throws_ok($$select pg_temp.vote(9, 1, 'milagro')$$, '42501', null, 'sin participación no vota');
select throws_ok($$select pg_temp.vote(1, 3, 'milagro')$$, 'Ese momento no es candidato.', 'rechazada: no votable');
select pg_temp.vote(n, 1, 'milagro') from generate_series(1, 5) n;  -- 5 votos (el del autor también vale)
select throws_ok($$select pg_temp.vote(5, 2, 'milagro')$$, '23505', 'Ya votaste esta categoría.', 'voto definitivo');
select pg_temp.vote(n, 1, 'frase_ano') from generate_series(1, 4) n;  -- 4: desierto
select pg_temp.vote(n, case when n <= 3 then 1 else 2 end, 'atraco') from generate_series(1, 6) n;  -- 3-3: compartido
select pg_temp.vote(n, 1 + (n - 1) % 4, 'fallo_ano') from generate_series(1, 8) n;  -- empate a 4: desierto
select pg_temp.as_user(8);
create temp table antes as select public.season_moments(921) j;
select ok((select j::text !~ '"(winner|deserted|votes|ballots|count|n|total|voters)":' from antes), 'el admin tampoco ve recuentos ni ganador antes de cerrar');
select ok((pg_temp.cat('milagro')->>'voted')::boolean is false, 'voted: solo el recibo propio');
update public.museum_moment_polls set votes_close_at = now() - interval '1 minute' where season_id = 921;
select throws_ok($$select pg_temp.vote(6, 1, 'milagro')$$, 'La votación de momentos no está abierta.', 'fuera de plazo no se vota');
select pg_temp.as_user(8);
select is(public.moment_session(921, 'close'), 'closed', 'cerrada');
select is((select count(*)::int from public.museum_moment_votes) + (select count(*)::int from public.museum_moment_ballots), 0, 'votos y recibos borrados');
select is((select string_agg(category || ':' || (select n from generate_series(1, 9) n where pg_temp.p(n) = author_id), ',' order by category, author_id)
             from public.museum_moments where winner), 'atraco:1,atraco:2,milagro:1', '5 votos gana, 3-3 compartido, 4 votos o cuádruple empate desierto');
select is(pg_temp.cat('frase_ano')->>'deserted', 'true', 'desierto visible tras cerrar');
select throws_ok($$select public.moment_session(921, 'open')$$, 'La votación ya está cerrada.', 'no se repite el recuento');
select ok(public.season_moments(921)::text !~ '"(votes|ballots|count|n|total|voters|voted)":', 'cerrada: sin recuentos');
select public.moment_moderate(pg_temp.id(1, 'milagro'), false, null);
select pg_temp.as_user(2);
select ok(not (pg_temp.cat('milagro')->'moments')::text like '%MO1%' and pg_temp.cat('milagro')->>'deserted' = 'false', 'un ganador retirado desaparece sin pasar a desierto');

select * from finish();
rollback;
