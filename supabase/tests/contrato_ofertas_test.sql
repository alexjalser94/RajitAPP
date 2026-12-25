begin;
create extension if not exists pgtap schema extensions;
select plan(23);

-- 0129 Ofertas de renovación. 901 evaluada, 902 siguiente. p1 gana el Balón de Oro; p2 juega; p3 solo vota/admin.
delete from public.seasons;
delete from public.matches;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
 (901, '2025/26', date '2025-07-01', date '2026-06-30'),
 (902, '2026/27', date '2026-07-01', date '2027-06-30');
insert into auth.users (id, email)
select ('a1290000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'of' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1290000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, ('a1290000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'of' || n, 'OF' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 3
  from generate_series(1, 3) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b1290000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c1290000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a1290000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create function pg_temp.offer(n int) returns uuid language sql as $$ select id from public.contract_offers where player_id = pg_temp.p(n) $$;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, date '2025-09-01' + i * 7, '00:00'::time, 'C' || i, true, true, false, 1, 0, now() - interval '1 minute', pg_temp.p(3)
  from generate_series(1, 5) i;
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(p), 'played' from generate_series(1, 5) i, generate_series(1, 2) p;
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 5) i, generate_series(1, 3) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(i), pg_temp.p(p), 'player', 7, '{}'::text[] from generate_series(1, 5) i, generate_series(1, 2) p, generate_series(1, 3) v;

select is(public.contract_renewal_r(76, 80, 70, 90), 77.5, '§11.1: R = 77,5');
select is(public.contract_renewal_r(76, null, 70, 90), 76.6667, 'O ausente: renormaliza');
select is(public.contract_offer_type(77.5, '{}', true, false), 'estrella', '77,5: estrella');
select is(public.contract_offer_type(10, '{balon_oro}', true, false), 'blindado', 'Balón de Oro: blindado');
select is(public.contract_offer_type(80, '{balon_plomo,revelacion}', true, false), 'ultima_oportunidad', 'Plomo prevalece sobre Revelación');
select is(public.contract_offer_type(99, '{}', false, true), 'practicas', 'debutante sin muestra: prácticas');

select pg_temp.as_user(3);
select public.contract_sync();
select is((select count(*)::int from public.contract_offers), 0, 'sin certificar: nada');
insert into public.museum_certifications (season_id) values (901);
insert into public.season_award_results (season_id, award_key, source, winner_ids) values (901, 'balon_oro', 'vote', array[pg_temp.p(1)]);
select public.contract_sync();
select is((select count(*)::int from public.contract_offers), 0, 'premios sin revelar: nada');
update public.season_award_results set revealed_at = now() where season_id = 901;
-- Con objetivos y ningún partido que cuente (anteriores a los objetivos): la liquidación nunca insertará nada.
insert into public.season_goals (season_id, player_id, slot, template_key, difficulty, params, baseline, status)
values (901, pg_temp.p(1), 1, 'goles', 'facil', '{"t":3}', '{}', 'active');
update public.matches set voting_closes_at = now() + interval '1 day' where id = pg_temp.m(5);
select public.contract_sync();
select is((select count(*)::int from public.contract_offers), 0, 'con una votación abierta la liquidación aún no ha podido correr');
update public.matches set voting_closes_at = now() - interval '1 minute' where id = pg_temp.m(5);
select public.contract_sync();
select public.contract_sync();
select is((select count(*)::int from public.contract_offers), 2, 'una oferta por participante, idempotente');
select is((select offer_type from public.contract_offers where player_id = pg_temp.p(1)), 'blindado', 'ganador del oro');

select ok(not has_table_privilege('authenticated', 'public.contract_offers', 'select'), 'sin acceso a la tabla');
select ok(not has_function_privilege('authenticated', 'public.contract_offers_generate()', 'execute'), 'generación interna');
select ok(not has_function_privilege('anon', 'public.contract_offer_respond(uuid, boolean)', 'execute'), 'anon no responde');

select pg_temp.as_user(2);
select is(public.player_contract_offer(pg_temp.p(1)), null, 'tercero no ve nada con la oferta pendiente');
select throws_ok(format('select public.contract_offer_respond(%L, true)', pg_temp.offer(1)), 'Esa oferta no existe.', 'no se responde la oferta ajena');
select pg_temp.as_user(1);
select ok(public.player_contract_offer() ? 'components', 'el dueño ve el informe');
select lives_ok(format('select public.contract_offer_respond(%L, true)', pg_temp.offer(1)), 'acepta');
select throws_ok(format('select public.contract_offer_respond(%L, false)', pg_temp.offer(1)), 'Ya respondiste a esta oferta.', 'doble respuesta');
select pg_temp.as_user(2);
select is(public.player_contract_offer(pg_temp.p(1))->>'signed', 'blindado', 'tercero ve el tipo tras responder');
select ok(not (public.player_contract_offer(pg_temp.p(1)) ?| array['r', 'components', 'status', 'type']), 'tercero sin R ni motivos');
update public.contract_offers set expires_at = clock_timestamp() where player_id = pg_temp.p(2);
select throws_ok(format('select public.contract_offer_respond(%L, true)', pg_temp.offer(2)), 'La oferta ha caducado.', 'fuera de plazo');
update public.contract_offers set expires_at = now() - interval '1 second' where player_id = pg_temp.p(2); -- la lectura usa now()
select is(public.player_contract_offer()->>'status' || '/' || (public.player_contract_offer()->>'signed'),
          case when (select offer_type from public.contract_offers where player_id = pg_temp.p(2)) = 'practicas'
               then 'expired/practicas' else 'expired/estandar' end, 'caducada: fallback');

select * from finish();
rollback;
