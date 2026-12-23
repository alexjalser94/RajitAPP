begin;
create extension if not exists pgtap with schema extensions;
select plan(24);

-- 0098 Temporadas. Siembra, permisos, admin_upsert_season, ventanas y season_over/closed/report_edit_closed por temporada.
select is((select count(*)::int from public.seasons), 1, 'siembra: una temporada');
select ok((select label ~ '^\d{4}/\d{2}$' and to_char(ends_on, 'MM-DD') = '06-30' from public.seasons), 'siembra: etiqueta y fin previsto 30/06');

select ok(not has_function_privilege('authenticated', 'public.season_windows()', 'execute')
      and not has_function_privilege('authenticated', 'public.season_of(date)', 'execute')
      and not has_function_privilege('authenticated', 'public.current_season()', 'execute'), 'ventanas internas');
select ok(has_function_privilege('authenticated', 'public.season_list()', 'execute')
      and not has_function_privilege('anon', 'public.season_list()', 'execute'), 'season_list solo authenticated');
select ok(has_function_privilege('authenticated', 'public.admin_upsert_season(smallint, text, date, date)', 'execute')
      and not has_function_privilege('anon', 'public.admin_upsert_season(smallint, text, date, date)', 'execute'), 'admin_upsert_season solo authenticated');

delete from public.matches;
delete from public.seasons;
insert into auth.users (id, email)
select ('a9800000-0000-0000-0000-00000000000' || n)::uuid, 'te' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b9800000-0000-0000-0000-00000000000' || n)::uuid, ('a9800000-0000-0000-0000-00000000000' || n)::uuid,
       'te' || n, 'TE' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 2) n;

-- A: pasada; B: empieza hace 10 días.
insert into public.seasons (label, starts_on, ends_on) values
  ('2001/02', current_date - 400, current_date - 60),
  ('2002/03', current_date - 10, current_date + 300);

select set_config('request.jwt.claims', '{"sub":"a9800000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select 1 from public.seasons$$, '42501', null, 'authenticated: sin lectura directa de seasons');
select throws_ok($$select public.admin_upsert_season(null, '2003/04', current_date + 400, current_date + 700)$$, '42501', 'Solo el admin.', 'no admin falla');
select is((select count(*)::int from public.season_list()), 2, 'season_list: miembro ve las temporadas');
reset role;

select set_config('request.jwt.claims', '{"sub":"a9800000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.admin_upsert_season(null, '2003/04', current_date + 700, current_date + 400)$$, 'P0001',
                 'La fecha de fin debe ser posterior al inicio.', 'fin <= inicio');
select throws_ok($$select public.admin_upsert_season(null, '2003/04', current_date + 200, current_date + 500)$$, 'P0001',
                 'Las fechas se solapan con otra temporada.', 'solape');
select throws_ok($$select public.admin_upsert_season(null, '2002/03', current_date + 400, current_date + 700)$$, 'P0001',
                 'Ya existe una temporada con esa etiqueta.', 'etiqueta duplicada');
select throws_ok($$select public.admin_upsert_season(32000::smallint, '2009/10', current_date + 4000, current_date + 4100)$$, 'P0001',
                 'Esa temporada no existe.', 'editar inexistente');
select isnt(public.admin_upsert_season(null, '2003/04', current_date + 400, current_date + 700), null::smallint, 'crear OK');
select lives_ok($$select public.admin_upsert_season((select id from public.season_list() where label = '2003/04'),
                 '2003/04', current_date + 401, current_date + 700)$$, 'editar OK');
reset role;

-- Ventanas
select is((select label from public.season_of(current_date - 5000)), '2001/02', 'antes de la primera: la primera');
select is((select label from public.season_of(current_date - 30)), '2001/02', 'hueco entre temporadas: la anterior');
select is((select label from public.season_of(current_date + 5000)), '2003/04', 'después de la última: la última');
select is((select label from public.current_season()), '2002/03', 'actual = B');

-- season_over solo mira B (la actual).
select ok(not public.season_over(), 'B sin partidos: no acabada');
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by) values
  ('c9800000-0000-0000-0000-000000000001', current_date - 100, '00:00', 'A1', true, false, 0, 0, now() + interval '1 day', 'b9800000-0000-0000-0000-000000000001'),
  ('c9800000-0000-0000-0000-000000000002', current_date - 5, '00:00', 'B1', true, true, 1, 0, now() - interval '1 day', 'b9800000-0000-0000-0000-000000000001'),
  -- 2003/04 (futura): fixture de un año posterior
  ('c9800000-0000-0000-0000-000000000003', current_date + 500, '00:00', 'C1', true, false, 0, 0, now() + interval '600 days', 'b9800000-0000-0000-0000-000000000001');
select ok(public.season_over(), 'B terminada (A sin terminar y C futura no afectan)');
select ok(public.season_closed(extract(year from current_date - 5)::int)
      and not public.season_closed(extract(year from current_date + 500)::int), 'season_closed solo con partidos de la ventana actual');
select ok(public.report_edit_closed('c9800000-0000-0000-0000-000000000001'), 'informe de A con B actual: cerrado');
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by) values
  ('c9800000-0000-0000-0000-000000000004', current_date - 2, '00:00', 'B2', true, false, 0, 0, now() + interval '1 day', 'b9800000-0000-0000-0000-000000000001');
select ok(not public.season_over() and not public.report_edit_closed('c9800000-0000-0000-0000-000000000002'),
          'B con partido sin terminar: abierta y con informes editables');
select ok((select ok from public.trophy_status('b9800000-0000-0000-0000-000000000001', extract(year from current_date)::int)
            where key = 'goat') is not null, 'trophy_status sigue respondiendo con varias temporadas');

select * from finish();
rollback;
