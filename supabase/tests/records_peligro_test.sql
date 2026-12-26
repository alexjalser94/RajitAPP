begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

-- 0145 Récords en peligro y avisos.
delete from public.matches;
delete from public.seasons;
delete from public.notifications;
update public.players set is_admin = false where is_admin;
insert into public.seasons (label, starts_on, ends_on) values ('2001/02', '2001-08-01', '2099-06-30');
create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1450000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1450000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a1450000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rp' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select pg_temp.p(n), ('a1450000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'rp_' || n, 'RP' || n, '{MC}', 'x/a.png', true, n = 1
  from generate_series(1, 3) n;
-- M1-M3 cerrados antes de la línea base; M4, después.
update public.press_state set record_notif_since = now() - interval '2 days' where id;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2001-09-01' + 7 * i, '00:00', 'RP' || i, true, true, 5, 5,
       case when i = 4 then now() - interval '1 day' else now() - interval '30 days' end, pg_temp.p(1) from generate_series(1, 4) i;
-- p1 marca M1-M3 y en M4 no; p2 marca M2 y M3 y falta a M4; p3 marca 4 en M4.
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(p), 'played' from (values (1, 1), (2, 1), (3, 1), (4, 1), (2, 2), (3, 2), (4, 3)) v(i, p);
insert into public.match_reports (match_id, player_id, goals, assists)
select pg_temp.m(i), pg_temp.p(p), g, 0
  from (values (1, 1, 1), (2, 1, 1), (3, 1, 1), (4, 1, 0), (2, 2, 1), (3, 2, 1), (4, 3, 4)) v(i, p, g);
select set_config('request.jwt.claims', '{"sub":"a1450000-0000-0000-0000-000000000001","role":"authenticated"}', true);
update public.records_cache set at = '-infinity' where id = 1;

create temp table d as select public.records_danger() j;
select ok((select jsonb_array_length(j) between 1 and 5 from d), 'entre 1 y 5 marcas');
select ok((select bool_and((e->>'distance')::int between 0 and 2) from d, jsonb_array_elements(j) e), 'solo lo que está al alcance');
select ok((select not (j::text ~ '(mercado_max|retos_balance|retos_perdida|pct|chapa:|"(n|votes|count)")') from d), 'sin euros, chapas ni recuentos');
select ok((select not exists (select 1 from d, jsonb_array_elements(j) e where e->>'key' = 'racha_goles' and e->>'player_id' = pg_temp.p(1)::text)),
          'racha cortada: no está en peligro');

select set_config('request.jwt.claims', '{}', true);
select ok(public.notif_derive_global() > 0, 'el barrido deriva');
create temp table n as select * from public.notifications where kind like 'record\_%';
select ok((select count(*) > 0 and bool_and(match_id = pg_temp.m(4)) from n), 'solo el partido cerrado tras migrar');
select ok((select params->'keys' ? 'goles_partido' from n where kind = 'record_batido' and player_id = pg_temp.p(3)), 'aviso al nuevo dueño');
select is((select count(*)::int from n where kind = 'record_perdido' and player_id in (pg_temp.p(1), pg_temp.p(2))
             and params->'keys' ? 'goles_partido'), 2, 'aviso a quienes la pierden');
select ok((select bool_and(not (params::text like '%chapa:%')) from n), 'sin claves minor');
select is((select count(*)::int from n group by player_id, kind, match_id having count(*) > 1), null, 'agrupado por partido');

update public.records_cache set at = '-infinity' where id = 1;
select public.notif_derive_global();
select is((select count(*) from public.notifications where kind like 'record\_%'), (select count(*) from n), 'reconstruir no duplica');
select ok(not public.notif_valid('record_perdido', pg_temp.m(4), null, pg_temp.p(3)), 'sin marca no se envía');
select ok(has_function_privilege('authenticated', 'public.records_danger()', 'execute')
          and not has_function_privilege('anon', 'public.records_danger()', 'execute'), 'RPC de miembros');
select ok(not has_function_privilege('authenticated', 'public.notif_derive_records()', 'execute'), 'interna sin grant');

-- Dos claves y una sin evento: se recorta, sin aviso ni push nuevos.
update public.notifications set params = jsonb_set(params, '{keys}', '["goles_partido", "racha_goles"]')
 where kind = 'record_batido' and player_id = pg_temp.p(3);
update public.records_cache set at = '-infinity' where id = 1;
select public.notif_derive_global();
select is((select params->'keys' from public.notifications where kind = 'record_batido' and player_id = pg_temp.p(3)),
          '["goles_partido"]'::jsonb, 'se recorta a las claves vigentes');
select ok(public.notif_valid('record_batido', pg_temp.m(4), null, pg_temp.p(3)), 'con claves vigentes se envía');

-- Rectificación: p3 no marcó.
update public.match_reports set goals = 0 where match_id = pg_temp.m(4) and player_id = pg_temp.p(3);
update public.records_cache set at = '-infinity' where id = 1;
select set_config('request.jwt.claims', '{"sub":"a1450000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.records_book_cached();
select ok((select not exists (select 1 from public.notifications where kind like 'record\_%' and params->'keys' ? 'goles_partido')),
          'ningún aviso afirma la marca invalidada');
select ok((select bool_and(not public.notif_valid(kind, match_id, ref_id, player_id) and read_at is not null)
             from public.notifications where kind like 'record\_%' and params->'keys' = '[]'), 'sin claves: leído y sin envío');

select * from finish();
rollback;
