begin;
create extension if not exists pgtap with schema extensions;
update private.mission_seed set since = '-infinity', v2_since = '-infinity';
select plan(81);

-- 0115: misiones v2. p1..p6 jugadores; W en 12 h (ventana), F terminado, H01..H10 historial, A/B futuros (rival).
insert into auth.users (id, email)
select ('a9700000-0000-0000-0000-00000000000' || n)::uuid, 'm2' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b9700000-0000-0000-0000-00000000000' || n)::uuid, ('a9700000-0000-0000-0000-00000000000' || n)::uuid,
       'm2' || n, '@m2' || n, '{MC}'::public.player_position[], 'x/a.png', true, now() - interval '200 days'
  from generate_series(1, 6) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9700000-0000-0000-0000-000000000001', (now() at time zone 'Europe/Madrid' + interval '12 hours')::date,
   (now() at time zone 'Europe/Madrid' + interval '12 hours')::time, 'Equipo 1', true, false, 0, 0, now() + interval '5 days'),
  ('c9700000-0000-0000-0000-000000000002', current_date - 3, '20:00', 'Equipo 1', true, true, 3, 1, now() - interval '1 day'),
  ('c9700000-0000-0000-0000-000000000003', current_date + 3, '20:00', ' equipo 10 ', true, false, 0, 0, now() + interval '9 days'),
  ('c9700000-0000-0000-0000-000000000004', current_date - 2, '20:00', 'Previo', true, true, 1, 1, now() - interval '1 day');
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
select ('c9700000-0000-0000-0000-0000000001' || lpad(n::text, 2, '0'))::uuid, current_date - 30 + n, '20:00', 'H' || n,
       true, true, 1, 0, now() - interval '10 days'
  from generate_series(1, 10) n;
insert into public.match_signups (match_id, player_id, status, signup_role)
select 'c9700000-0000-0000-0000-000000000001', ('b9700000-0000-0000-0000-00000000000' || n)::uuid, 'approved', 'player'
  from generate_series(1, 6) n;
insert into public.attendance (match_id, player_id, role)
select 'c9700000-0000-0000-0000-000000000002', ('b9700000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 3) n;

-- Predicado de chapas (enteros) y datos ausentes.
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{"n":10,"b":{"escopeta":3}}'), true, 'bp 3000, N=10: 3 vale');
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{"n":10,"b":{"escopeta":4}}'), false, 'bp 3000, N=10: 4 no');
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{"n":12,"b":{"escopeta":3}}'), true, 'N=12: 3 vale');
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{"n":12,"b":{"escopeta":4}}'), false, 'N=12: 4 no (suelo)');
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{"n":20,"b":{"escopeta":6}}'), true, 'N=20: 6 vale');
select is(public.mission_check('{"badge_ge":"muro"}', '{"bp":3000}', '{"n":12,"b":{"muro":3}}'), false, 'positiva N=12: 3 no llega (techo)');
select is(public.mission_check('{"badge_ge":"muro"}', '{"bp":3000}', '{"n":12,"b":{"muro":4}}'), true, 'positiva N=12: 4 vale');
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{"n":2,"b":{}}'), null, 'N=2: no evaluable');
select is(public.mission_check('{"badge_le":"escopeta"}', '{"bp":3000}', '{}'), null, 'sin papeletas: NULL');
select is(public.mission_check('{"goals_ge":"g","cards_eq0":true}', '{"g":1}', '{"rep":false}'), null, 'sin informe: NULL');
select is(public.mission_check('{"badge_le":"escopeta","goals_ge":"g"}', '{"g":1,"bp":0}', '{"rep":true,"g":2,"n":5,"b":{"escopeta":1}}'),
  false, 'compuesta: AND');
select is(public.mission_check('{"badge_le":"mecha_corta","cards_eq0":true}', '{"bp":0}', '{"rep":false,"n":5,"b":{"mecha_corta":1}}'),
  false, 'compuesta: una falsa y otra desconocida => false');
select is(public.mission_check('{"badge_le":"mecha_corta","cards_eq0":true}', '{"bp":0}', '{"rep":false,"n":5,"b":{}}'),
  null, 'compuesta: una cierta y otra desconocida => NULL');
select is(public.mission_check('{}', '{}', '{"rep":true}'), null, 'sin condiciones: NULL');

-- Rival en odds, pesos y tasa adaptativa.
select is(round(public.mission_rival_adjust(0.5, 2, 1), 4), 0.4194, 'p=0,5, k=+2: 0,4194');
select is(round(public.mission_rival_adjust(0.5, -2, 1), 4), 0.5806, 'p=0,5, k=-2: 0,5806');
select is(round(public.mission_rival_adjust(0.5, 2, 0), 4), 0.5000, 'sens 0: sin cambio');
select is(public.mission_level_weights('[30,45,20,5]', array['facil', 'media', 'dificil']),
  '{"facil":31.58,"media":47.37,"dificil":21.05}'::jsonb, 'renormalización sin legendaria');

insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp, settled_status, settled_at)
select ('c9700000-0000-0000-0000-0000000001' || lpad(n::text, 2, '0'))::uuid, ('b9700000-0000-0000-0000-00000000000' || p)::uuid,
       'player', 'x', 'facil', '{}', 1, 10,
       case when p = 2 then case when n <= 8 then 'completed' else 'failed' end
            when p = 3 then case when n <= 2 then 'completed' else 'failed' end
            else case when n <= 4 then 'completed' else 'void' end end,
       now() - make_interval(days => 20 - n)
  from generate_series(1, 10) n, generate_series(2, 4) p;
select is(public.mission_band('b9700000-0000-0000-0000-000000000002', 'c9700000-0000-0000-0000-000000000001'),
  '[8,32,45,15]'::jsonb, 'tasa 8/10');
select is(public.mission_band('b9700000-0000-0000-0000-000000000003', 'c9700000-0000-0000-0000-000000000001'),
  '[55,35,9,1]'::jsonb, 'tasa 2/10');
select is(public.mission_band('b9700000-0000-0000-0000-000000000004', 'c9700000-0000-0000-0000-000000000001'),
  '[30,45,20,5]'::jsonb, 'anuladas no cuentan: < 5 válidas => base');

-- Clasificación y rival congelado.
insert into public.league_standings (fetched_at, rows)
select now() - interval '2 hours', jsonb_agg(jsonb_build_object('pos', n, 'name', case when n = 5 then 'Nosotros' else 'Equipo ' || n end,
                                                                'pj', 5, 'isUs', n = 5))
  from generate_series(1, 10) n;
select is(public.mission_rival_calc('c9700000-0000-0000-0000-000000000001')->>'k', '2', 'rival 1.º de 10: k=+2');
select is(public.mission_rival_calc('c9700000-0000-0000-0000-000000000003')->>'k', '-2', 'rival 10.º (mayúsculas/espacios): k=-2');
select is(public.mission_rival_ctx('c9700000-0000-0000-0000-000000000001')->>'k', '2', 'snapshot congelado');
select is(public.mission_rival_calc('c9700000-0000-0000-0000-000000000002')->>'reliable', 'false',
  'clasificación posterior al partido: no fiable, k=0');
insert into public.league_standings (fetched_at, rows)
select now() - interval '1 hour', jsonb_agg(jsonb_build_object('pos', 11 - n, 'name', case when n = 5 then 'Nosotros' else 'Equipo ' || n end,
                                                               'pj', 2, 'isUs', n = 5))
  from generate_series(1, 10) n;
select is(public.mission_rival_calc('c9700000-0000-0000-0000-000000000001') - 'standings_id',
  '{"k":0,"reliable":false,"rival_pos":10,"own_pos":6,"n":10}'::jsonb, 'pj < 3: k=0 no fiable');
select is(public.mission_rival_ctx('c9700000-0000-0000-0000-000000000001')->>'k', '2', 'cambio posterior no altera el snapshot');
select throws_ok($$select public.league_standings_save('[{"pos":1,"name":"A","pj":1,"isUs":true},{"pos":2,"name":"B","pj":1,"isUs":true}]')$$,
  '22023', null, 'save valida un único equipo propio');
select ok(has_function_privilege('service_role', 'public.league_standings_save(jsonb)', 'execute')
          and not has_function_privilege('authenticated', 'public.league_standings_save(jsonb)', 'execute')
          and not has_function_privilege('authenticated', 'public.mission_pick_v2(uuid, uuid, text, jsonb, jsonb)', 'execute')
          and not has_table_privilege('authenticated', 'public.league_standings', 'select')
          and not has_table_privilege('anon', 'public.mission_match_context', 'select')
          and not has_table_privilege('authenticated', 'public.mission_match_context', 'select'), 'permisos');

-- Sorteo v2 con historial sintético: p2 (15 partidos) y p3..p5 (10) de campo.
create temp table ctx as
select coalesce(jsonb_agg(jsonb_build_object('m', gen_random_uuid(), 'p', ('b9700000-0000-0000-0000-00000000000' || p)::uuid,
         'd', current_date - 100 + i, 'k', '20:00:00', 'rc', 'field',
         'f', jsonb_build_object('s', 5 + (i % 4), 'mvp', i % 7 = 0, 'dandy', false, 'vaya', i % 9 = 0, 'n', 10,
                                 'b', jsonb_build_object('escopeta', (i + p) % 5, 'muro', i % 3), 'rep', true, 'g', i % 3,
                                 'a', (i + 1) % 3, 'cards', (i % 6 = 0)::int, 'pen', 0, 'og', 0, 'd', (i % 5) - 1,
                                 'gf', 2, 'ga', i % 3))), '[]') j
  from generate_series(2, 5) p, generate_series(1, 15) i where p = 2 or i <= 10;
create temp table pk1 as
select * from public.mission_pick_v2('c9700000-0000-0000-0000-000000000001', 'b9700000-0000-0000-0000-000000000002', 'player',
                                     (select j from ctx), '{"k":0,"reliable":true}');
select ok((select params->>'_v' = '2' and params->>'_why' = 'normal' and params ? '_p' and params ? '_sk' from pk1),
  'v2 con historial: estimada y marcada');
select ok((select (params->>'_p')::numeric between 0.05 and 0.95 from pk1), 'probabilidad dentro de [0,05; 0,95]');
select results_eq($$select * from public.mission_pick_v2('c9700000-0000-0000-0000-000000000001', 'b9700000-0000-0000-0000-000000000002',
                     'player', (select j from ctx), '{"k":0,"reliable":true}')$$, $$select * from pk1$$, 'determinista');
select is((select (params->>'_k')::int from public.mission_pick_v2('c9700000-0000-0000-0000-000000000001',
            'b9700000-0000-0000-0000-000000000002', 'player', (select j from ctx), '{"k":2,"reliable":false}')), 0,
  'rival no fiable: k=0');
insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
select 'c9700000-0000-0000-0000-000000000004', 'b9700000-0000-0000-0000-000000000002', 'player', mission_key, difficulty, params, 1, 10
  from pk1;
select ok((select (p.params->>'_sk' <> (select params->>'_sk' from pk1) and (p.params->>'_relax')::int = 0)
                  or (p.params->>'_relax')::int > 0
             from public.mission_pick_v2('c9700000-0000-0000-0000-000000000001', 'b9700000-0000-0000-0000-000000000002',
                    'player', (select j from ctx), '{"k":0,"reliable":true}') p),
  'antirrepetición: semántica reciente excluida o relajación trazada');

-- my_mission v2: incorporación (sin historial real), congelada, sin claves privadas, solo la propia.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table mm1 as select public.my_mission('c9700000-0000-0000-0000-000000000001') j;
select ok((select j ? 'key' and j ? 'rival' and j ? 'habitual' from mm1), 'p1 recibe misión v2 con rival');
select ok((select not exists (select 1 from jsonb_object_keys(j) k where k like '\_%') and j::text not like '%"\_%' from mm1),
  'ninguna clave privada en la salida');
select is(public.my_mission('c9700000-0000-0000-0000-000000000001'), (select j from mm1), 'reabrir: la misma');
select is((select j->'rival'->>'level' from mm1), 'muy_dificil', 'rival del snapshot congelado');
select is(public.match_missions('c9700000-0000-0000-0000-000000000001'), null, 'sin expedientes antes de results_visible');
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select ok(public.my_mission('c9700000-0000-0000-0000-000000000001') is not null and not (public.my_mission('c9700000-0000-0000-0000-000000000001') ? 'player_id'),
  'p6 recibe la suya, sin id');
reset role;
select is((select params->>'_why' from public.mission_assignments where match_id = 'c9700000-0000-0000-0000-000000000001'
            and player_id = 'b9700000-0000-0000-0000-000000000001'), 'incorporacion', 'sin historial: catálogo provisional');

-- Materialización tardía v2 y dinero: lo anterior intacto, la v2 se fija una sola vez.
insert into public.ballots (match_id, voter_id)
select 'c9700000-0000-0000-0000-000000000002', ('b9700000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 3) n;
insert into public.ratings (match_id, target_id, kind, score)
select 'c9700000-0000-0000-0000-000000000002', ('b9700000-0000-0000-0000-00000000000' || t)::uuid, 'player', 8
  from generate_series(1, 3) t, generate_series(1, 3);
select set_config('request.jwt.claims', '{"sub":"a9700000-0000-0000-0000-000000000001","role":"authenticated"}', true);
create temp table ex0 as select coalesce(sum(delta), 0) s from public.market_extras(null) where match_id <> 'c9700000-0000-0000-0000-000000000002';
select public.mission_materialize('c9700000-0000-0000-0000-000000000002');
select is((select count(*) filter (where params->>'_v' = '2') from public.mission_assignments
            where match_id = 'c9700000-0000-0000-0000-000000000002'), 3::bigint, 'materializa v2 a quien jugó');
select is((select coalesce(sum(delta), 0) from public.market_extras(null) where match_id <> 'c9700000-0000-0000-0000-000000000002'),
  (select s from ex0), 'market_extras de otros partidos sin cambios');
update public.matches set voting_closes_at = now() - interval '60 days' where id = 'c9700000-0000-0000-0000-000000000002'; -- plazo vencido
select public.mission_settle('c9700000-0000-0000-0000-000000000002');
select is(public.mission_settle('c9700000-0000-0000-0000-000000000002'), 0, 'segundo cierre: nada que fijar');
select ok((select count(*) > 0 from public.mission_assignments where match_id = 'c9700000-0000-0000-0000-000000000002'
             and settled_status = 'completed')
          and (select sum(delta) from public.market_extras(null) where source = 'mission'
                and match_id = 'c9700000-0000-0000-0000-000000000002')
            = (select sum(reward) from public.mission_assignments where match_id = 'c9700000-0000-0000-0000-000000000002'
                and settled_status = 'completed'), 'v2 cumplida: paga el reward congelado una vez');

-- Informe ausente (p1, p2, p3, p5, p6) y compuestas: p3 chapa ya fallida, p4 todo cierto, p5/p6 falta el informe.
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9700000-0000-0000-0000-000000000005', current_date - 3, '20:00', 'Informes', true, true, 2, 1, now() - interval '1 day');
insert into public.attendance (match_id, player_id, role)
select 'c9700000-0000-0000-0000-000000000005', ('b9700000-0000-0000-0000-00000000000' || n)::uuid, 'played' from generate_series(1, 6) n;
insert into public.ballots (match_id, voter_id)
select 'c9700000-0000-0000-0000-000000000005', ('b9700000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 3) n;
insert into public.ratings (match_id, target_id, kind, score, badges)
select 'c9700000-0000-0000-0000-000000000005', ('b9700000-0000-0000-0000-00000000000' || t)::uuid, 'player', 7,
       case when t = 3 then '{mecha_corta}'::text[] else '{}'::text[] end
  from generate_series(1, 6) t, generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals)
values ('c9700000-0000-0000-0000-000000000005', 'b9700000-0000-0000-0000-000000000004', 1);
insert into public.mission_assignments (match_id, player_id, role, mission_key, difficulty, params, reward, xp)
select 'c9700000-0000-0000-0000-000000000005', ('b9700000-0000-0000-0000-00000000000' || v.n)::uuid, 'player', v.k, 'facil',
       v.p || '{"_v":"2"}', 1, 10
  from (values (1, 'sin_tarjetas', '{}'::jsonb), (2, 'goles_min', '{"g":1}'), (3, 'impulsos', '{"bp":0}'),
               (4, 'mirilla', '{"g":1,"bp":0}'), (5, 'mirilla', '{"g":1,"bp":0}'), (6, 'impulsos', '{"bp":0}')) v(n, k, p);
select is((select array_agg(state order by player_id) from public.mission_results_calc('c9700000-0000-0000-0000-000000000005')),
  array['pending', 'pending', 'failed', 'completed', 'pending', 'pending'], 'antes del plazo: solo lo ya decidido');
update public.matches set voting_closes_at = now() - interval '60 days' where id = 'c9700000-0000-0000-0000-000000000005'; -- plazo vencido
select is((select array_agg(state order by player_id) from public.mission_results_calc('c9700000-0000-0000-0000-000000000005')),
  array['failed', 'void', 'failed', 'completed', 'void', 'failed'], 'tras el plazo sin informe: «no hacer» fallida, «hacer» anulada');
update public.mission_assignments set mission_key = 'sin_lios'
 where match_id = 'c9700000-0000-0000-0000-000000000005' and player_id = 'b9700000-0000-0000-0000-000000000001';
select is((select state from public.mission_results_calc('c9700000-0000-0000-0000-000000000005')
            where player_id = 'b9700000-0000-0000-0000-000000000001'), 'failed', 'sin_lios sin informe tras el plazo: fallida');

-- 0134: especiales. Catálogo filtrado a la clave de t.keys (solo en esta transacción): sale si activa, si no NULL.
alter function public.mission_templates() rename to mission_templates_all;
create function public.mission_templates()
returns table (key text, role text, family text, semantic text, sens numeric, cond jsonb, grid jsonb, name text, goal text)
language sql stable set search_path = '' as $$
  select * from public.mission_templates_all() t where t.key = current_setting('t.keys')
$$;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at) values
  ('c9700000-0000-0000-0000-000000000010', '2030-12-15', '20:00', 'D', true, false, 0, 0, '2030-12-20'),
  ('c9700000-0000-0000-0000-000000000011', '2030-10-15', '20:00', 'O', true, false, 0, 0, '2030-10-20');
create function pg_temp.ctx(p_vaya boolean, p_rc text default 'field') returns jsonb language sql as $$
  select jsonb_agg(jsonb_build_object('m', gen_random_uuid(), 'p', ('b9700000-0000-0000-0000-00000000000' || p)::uuid,
           'd', current_date - 100 + i, 'k', '20:00:00', 'rc', p_rc,
           'f', jsonb_build_object('s', 5 + (i % 4), 'mvp', i % 7 = 0, 'dandy', false, 'vaya', p_vaya and i = 10, 'n', 10,
                  'b', jsonb_build_object('escopeta', 5 - (i % 4), 'mecha_corta', i % 2, 'muro', i % 3, 'equipo', i % 4),
                  'rep', true, 'g', i % 3, 'a', (i + 1) % 3, 'cards', 0, 'pen', 0, 'og', 0, 'd', 1, 'gf', 2, 'ga', case when p_rc = 'coach' then i % 4 else i % 3 end)))
    from generate_series(2, 5) p, generate_series(1, 10) i
$$;
create function pg_temp.sp(p_key text, p_k int, p_pos int, p_own int, p_rel boolean, p_vaya boolean, p_match int)
returns text language plpgsql as $$
declare v text; v_role text := case when p_key in ('sp_numancia', 'dt_autobus') then 'coach' else 'player' end;
begin
  perform set_config('t.keys', p_key, true);
  select mission_key into v from public.mission_pick_v2(('c9700000-0000-0000-0000-0000000000' || p_match)::uuid,
    'b9700000-0000-0000-0000-000000000002', v_role, pg_temp.ctx(p_vaya, case when v_role = 'coach' then 'coach' else 'field' end),
    jsonb_build_object('k', p_k, 'reliable', p_rel, 'rival_pos', p_pos, 'own_pos', p_own, 'n', 10));
  return v;
end $$;
select is(pg_temp.sp(v.k, v.r, v.pos, v.own, v.rel, v.vaya, v.m), case when v.ok then v.k end, v.k || ': ' || v.why)
  from (values
    ('sp_leyenda', 0, 5, 5, true, false, 11, true, 'récord a tiro'),
    ('sp_navidad', 0, 5, 5, true, false, 10, true, 'diciembre'),
    ('sp_navidad', 0, 5, 5, true, false, 11, false, 'octubre no'),
    ('sp_companeros', 0, 5, 5, true, false, 11, true, 'siempre'),
    ('sp_david', 2, 2, 5, true, false, 11, true, 'muy difícil'),
    ('sp_david', 1, 3, 5, true, false, 11, false, 'difícil no basta'),
    ('sp_david', 2, 1, 5, false, false, 11, false, 'clasificación no fiable'),
    ('sp_gigantes', 2, 1, 5, true, false, 11, true, 'líder'),
    ('sp_gigantes', 2, 2, 5, true, false, 11, false, 'segundo no'),
    ('sp_gigantes', 2, 1, 5, false, false, 11, false, 'no fiable'),
    ('sp_supervivencia', 2, 1, 5, true, false, 11, true, 'muy difícil'),
    ('sp_colista', -2, 10, 5, true, false, 11, true, 'último'),
    ('sp_colista', -2, 9, 5, true, false, 11, false, 'penúltimo no'),
    ('sp_contemplaciones', -1, 7, 5, true, false, 11, true, 'asequible'),
    ('sp_contemplaciones', 0, 5, 6, true, false, 11, false, 'igualado no'),
    ('sp_trampa', -1, 8, 5, true, false, 11, true, 'zona baja'),
    ('sp_trampa', -2, 10, 5, true, false, 11, false, 'colista no'),
    ('sp_barro', 1, 3, 5, true, false, 11, true, 'difícil'),
    ('sp_barro', 0, 5, 6, true, false, 11, false, 'igualado no'),
    ('sp_golpe', 0, 4, 5, true, false, 11, true, 'por encima'),
    ('sp_golpe', 0, 6, 5, true, false, 11, false, 'por debajo no'),
    ('sp_golpe', 0, 4, 5, false, false, 11, false, 'no fiable'),
    ('sp_redencion_escopeta', 0, 5, 5, true, true, 11, true, 'tras ser ÑVP'),
    ('sp_redencion_escopeta', 0, 5, 5, true, false, 11, false, 'sin actuación mala no'),
    ('sp_redencion_mecha_corta', 0, 5, 5, true, true, 11, false, 'no es la más frecuente'),
    ('sp_numancia', 2, 1, 5, true, false, 11, true, 'DT ante muy difícil'),
    ('sp_numancia', 1, 3, 5, true, false, 11, false, 'DT difícil no basta'),
    ('dt_autobus', 1, 3, 5, true, false, 11, true, 'DT difícil'),
    ('dt_autobus', -1, 7, 5, true, false, 11, false, 'DT rival fácil no')
  ) v(k, r, pos, own, rel, vaya, m, ok, why);
select set_config('t.keys', 'sp_gigantes', true);
create temp table gg as select * from public.mission_pick('c9700000-0000-0000-0000-000000000001',
  'b9700000-0000-0000-0000-000000000002', 'player', jsonb_build_object('_v2', pg_temp.ctx(false)));
select is((select mission_key from gg), 'sp_gigantes', 'despachador: rival_pos del snapshot');
select is((select params->>'t' from gg), '6.5', 'umbral: habitual en múltiplos de 0,5');
select is((select (params->>'_sk') || '/' || (params->>'_fam') from gg), 'gigantes/especial', 'semántica y familia');
select is((select count(*)::int from public.mission_templates_all() where family = 'especial'), 19, '19 claves especiales');
select * from finish();
rollback;
