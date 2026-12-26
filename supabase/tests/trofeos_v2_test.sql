begin;
create extension if not exists pgtap with schema extensions;
select plan(42);

-- 0131: trophy_status_extra. challenge_results_core se sustituye por un stub SOLO en esta transacción.
delete from public.matches;
delete from public.seasons;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value
select 981 + i, (2001 + i) || '/' || lpad((2 + i)::text, 2, '0'), make_date(2001 + i, 8, 1), make_date(2002 + i, 6, 30)
  from generate_series(0, 4) i;
insert into auth.users (id, email)
select ('a1310000-0000-0000-0000-00000000000' || n)::uuid, 'x131' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b1310000-0000-0000-0000-00000000000' || n)::uuid, ('a1310000-0000-0000-0000-00000000000' || n)::uuid,
       'x131' || n, 'X131' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 4) n;
create function pg_temp.p(n int) returns uuid language sql immutable as
$$ select ('b1310000-0000-0000-0000-00000000000' || n)::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as
$$ select ('c1310000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.t(n int, k text) returns boolean language sql as
$$ select v.ok from public.trophy_status_extra(pg_temp.p(n)) v where v.key = k $$;
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at)
select pg_temp.m(i), date '2001-09-01' + i, 'R' || i, 900 + i, true, true, 1, 0, now() - interval '1 day'
  from generate_series(1, 30) i;

select is((select count(*)::int from public.trophies where sort between 313 and 335 and secret and not season and not revocable), 23,
          '23 secretos (313-335)');
select is((select count(*)::int from public.trophies where sort between 313 and 335 and negative), 3, '3 negativos');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_extra(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.trophy_status_extra(uuid)', 'execute'), 'sin grant');
select is((select count(*)::int from public.trophy_status_extra(pg_temp.p(4)) v where v.ok), 0, 'sin datos, nada');
select is((select array_agg(key order by key) from public.trophy_status_extra(pg_temp.p(4))),
          (select array_agg(key order by key) from public.trophies where sort between 313 and 339), 'las 27 claves');

-- Retos: p3 gana a p1 en m1-m2 (bestia negra); p1 gana m3-m12 (10 seguidas, 3 revanchas); p2 propone y pierde 5.
create temp table st (i int, a int, b int, w int);
insert into st select i, 3, 1, 3 from generate_series(1, 2) i;
insert into st select i, 1, 3, 1 from generate_series(3, 12) i;
insert into st select i, 2, 4, 4 from generate_series(13, 17) i;
insert into public.challenges (id, match_id, sender_id, receiver_id, modality, stake, status, decided_at)
select pg_temp.m(i), pg_temp.m(i), pg_temp.p(a), pg_temp.p(b), 'paquetes', 10, 'accepted', now() + i * interval '1 min' from st;
update public.challenges set parent_id = pg_temp.m(1) where id in (pg_temp.m(3), pg_temp.m(4), pg_temp.m(5));
grant select on st to public;
create or replace function public.challenge_results_core(p_match uuid default null)
returns table (challenge_id uuid, match_id uuid, sender_id uuid, receiver_id uuid, modality text, stake numeric,
               state text, winner_id uuid, metric_a numeric, metric_b numeric)
language sql stable set search_path = '' as $$
  select pg_temp.m(s.i), pg_temp.m(s.i), pg_temp.p(s.a), pg_temp.p(s.b), 'paquetes', 10::numeric, 'win', pg_temp.p(s.w),
         null::numeric, null::numeric
    from pg_temp.st s
$$;
select ok(pg_temp.t(1, 'verdugo'), 'verdugo: 10 seguidas');
select ok(pg_temp.t(1, 'john_wick'), 'john wick: 3 revanchas');
select ok(pg_temp.t(1, 'justicia_poetica'), 'justicia poética: ganar a la bestia negra');
select ok(pg_temp.t(1, 'cobrador_frac'), 'cobrador: 100 ganados');
select ok(not pg_temp.t(1, 'hacienda_me_persigue'), 'hacienda: 20 perdidos no');
select ok(pg_temp.t(3, 'hacienda_me_persigue'), 'hacienda: 100 perdidos');
select ok(pg_temp.t(2, 'mucho_ruido'), 'mucho ruido: 5 derrotas propuestas');
select ok(not pg_temp.t(3, 'mucho_ruido'), 'mucho ruido: perder lo ajeno no cuenta');
select ok(pg_temp.t(3, 'sin_miedo_exito'), 'sin miedo: 10 aceptados seguidos');
select ok(not pg_temp.t(1, 'sin_miedo_exito'), 'sin miedo: 2 no');

-- Contrato (p1).
insert into public.contract_events (event_key, season_id, player_id, event_type, match_id, new_role, new_status, rules_version)
select 'x131:' || row_number() over (), v.s, pg_temp.p(1), v.t, pg_temp.m(v.m), v.r, v.st, 2
  from (values (981, 'emitido', 1, 'parche', null), (981, 'rol', 12, 'fondo', null), (981, 'rol', 13, 'rotacion', null),
               (981, 'rol', 14, 'pieza', null), (981, 'rol', 15, 'franquicia', null),
               (981, 'estado', 2, null, 'transferible'), (981, 'rehabilitado', 3, null, null),
               (981, 'estado', 4, null, 'intocable'), (981, 'rehabilitado', 16, null, null)) v(s, t, m, r, st);
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(1), 'played' from generate_series(1, 11) i;
insert into public.contract_offers (season_id, player_id, offer_type, components, rules_version, status, expires_at)
values (981, pg_temp.p(1), 'supervivencia', '{}', 2, 'accepted', now()),
       (982, pg_temp.p(1), 'blindado', '{}', 2, 'accepted', now()),
       (981, pg_temp.p(2), 'blindado', '{}', 2, 'rejected', now());
select ok(pg_temp.t(1, 'contrato_primero') and pg_temp.t(1, 'contrato_negociador') and pg_temp.t(1, 'contrato_blindado'), 'contrato y firmas');
select ok(not pg_temp.t(2, 'contrato_negociador'), 'oferta rechazada no cuenta');
select ok(pg_temp.t(1, 'contrato_intocable'), 'intocable 5+ partidos');
select ok(pg_temp.t(1, 'contrato_estable'), 'mismo rol 10+ partidos');
select ok(pg_temp.t(1, 'contrato_franquicia') and not pg_temp.t(1, 'contrato_patrimonio'), 'roles alcanzados');
select ok(pg_temp.t(1, 'contrato_ascensor'), '5 roles');
select ok(pg_temp.t(1, 'contrato_expediente') and pg_temp.t(1, 'contrato_segunda') and pg_temp.t(1, 'contrato_despacho'), 'crisis y rehabilitaciones');
select ok(pg_temp.t(1, 'contrato_resurreccion'), 'transferible a intocable');
select ok(pg_temp.t(1, 'contrato_abismo'), 'supervivencia a blindado');
update public.contract_events set voided_at = now() where player_id = pg_temp.p(1);
select ok(not pg_temp.t(1, 'contrato_primero'), 'eventos anulados no cuentan');
insert into public.contract_events (event_key, season_id, player_id, event_type, rules_version)
select 'x131a:' || i, 981 + i, pg_temp.p(1), 'archivado', 2 from generate_series(0, 3) i;
select ok(not pg_temp.t(1, 'contrato_coleccion'), '4 temporadas archivadas no');
insert into public.contract_events (event_key, season_id, player_id, event_type, rules_version)
values ('x131a:4', 985, pg_temp.p(1), 'archivado', 2);
select ok(pg_temp.t(1, 'contrato_coleccion'), '5 sí');

-- Objetivos (p2).
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, status, result, rules_version, params)
select 981, pg_temp.p(2), i, 'k' || i, 'legendaria', 'active', case when i <= 3 then 'completed' else 'failed' end, 2,
       jsonb_build_object('family', 'f' || i)
  from generate_series(1, 5) i;
select ok(pg_temp.t(2, 'obj_sin_miedo'), 'sin miedo al papel: 5 difíciles, 3 cumplidos');
select ok(not pg_temp.t(2, 'obj_galactico'), '3 legendarios no');
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, status, result, rules_version, params)
select 982, pg_temp.p(2), i, 'k' || i, 'legendaria', 'active', 'completed', 2, '{"family":"goles"}' from generate_series(1, 2) i;
select ok(pg_temp.t(2, 'obj_galactico'), '5 legendarios sí');

-- my_trophies los concede y Colón no los exige (definición).
select set_config('request.jwt.claims', '{"sub":"a1310000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select cmp_ok((select count(*)::int from public.my_trophies(2001)), '>=', 339, 'todo el catálogo');
select ok(exists (select 1 from public.player_trophies where player_id = pg_temp.p(1) and trophy_key = 'verdugo'), 'my_trophies concede');
select ok((select bool_and(not colon) from public.trophies where key in ('john_wick', 'justicia_poetica')), 'Colón excluye');
-- 0134: trofeos de misiones (p4). N-1 no, N sí; anuladas, fallidas y sin fijar no cuentan.
create function pg_temp.mi(a int, b int, prm jsonb, st text default 'completed') returns void language sql as $$
  insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp, settled_status, settled_at)
  select pg_temp.m(i), pg_temp.p(4), 'player', 'k' || i, 'facil',
         jsonb_build_object('_fam', 'f' || i, '_sk', 's' || i) || prm, 1, 10, st, case when st is not null then now() end
    from generate_series(a, b) i
$$;
select pg_temp.mi(1, 4, '{"_k":2,"_sk":"redencion"}');
select pg_temp.mi(5, 7, '{}');
select pg_temp.mi(8, 8, '{"_k":2,"_sk":"redencion"}', 'void');
select pg_temp.mi(9, 9, '{"_k":2,"_sk":"redencion"}', 'failed');
select pg_temp.mi(10, 10, '{"_k":2,"_sk":"redencion"}', null);
select ok(not pg_temp.t(4, 'agente_camaleon'), 'camaleón: 7 familias no');
select ok(not pg_temp.t(4, 'contra_viento'), 'contra viento: 4 no');
select ok(not pg_temp.t(4, 'especialista_redencion'), 'redención: 4 no');
select pg_temp.mi(11, 11, '{"_k":2,"_sk":"corrige:escopeta","_fam":"f1"}');
select ok(pg_temp.t(4, 'contra_viento'), 'contra viento: 5 sí');
select ok(pg_temp.t(4, 'especialista_redencion'), 'redención: 5 sí (corrige: y redencion)');
select ok(not pg_temp.t(4, 'agente_camaleon') and not pg_temp.t(4, 'enemigo_rutina'), '7 familias y 5 plantillas no');
select pg_temp.mi(12, 15, '{"_fam":"f1"}');
select ok(not pg_temp.t(4, 'enemigo_rutina'), 'rutina: 9 distintas no');
select pg_temp.mi(16, 16, '{}');
select ok(pg_temp.t(4, 'enemigo_rutina'), 'rutina: 10 distintas sí');
select ok(pg_temp.t(4, 'agente_camaleon'), 'camaleón: 8 familias sí');
select * from finish();
rollback;
