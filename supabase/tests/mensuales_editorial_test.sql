begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

-- 0140: voto mensual retirado y especial mensual. Mar-2020 se publica; Abr-2020 está marcado como anterior a la migración.
delete from public.matches;
insert into auth.users (id, email)
select ('a9140000-0000-0000-0000-00000000000' || n)::uuid, 'mx' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b9140000-0000-0000-0000-00000000000' || n)::uuid, ('a9140000-0000-0000-0000-00000000000' || n)::uuid,
       'mx' || n, 'MX' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 6) n;
create function pg_temp.m(id text) returns uuid language sql as $$ select ('c9140000-0000-0000-0000-0000000000' || id)::uuid $$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9140000-0000-0000-0000-00000000000' || n)::uuid $$;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(x.id), x.d::date, '00:00', 'V' || x.id, true, true, 1, 0, x.d::date + 1, pg_temp.p(1)
  from (values ('11', '2020-03-05'), ('12', '2020-03-12'), ('21', '2020-04-02'), ('22', '2020-04-09')) x(id, d);
insert into public.attendance (match_id, player_id, role)
select m.id, pg_temp.p(p), 'played' from public.matches m, generate_series(1, 2) p;
insert into public.ballots (match_id, voter_id) select m.id, pg_temp.p(v) from public.matches m, generate_series(4, 6) v;
insert into public.ratings (match_id, target_id, kind, score)
select m.id, pg_temp.p(p), 'player', 10 - 2 * p from public.matches m, generate_series(1, 2) p, generate_series(1, 3);
insert into public.press_issues (issue_type, month, state) values ('extra', '2020-04-01', 'omitted');

-- Encuesta histórica cerrada.
insert into public.month_polls (month, closes_at) values ('2020-03-01', now() - interval '1 day');
insert into public.month_ballots (month, voter_id) select '2020-03-01', pg_temp.p(v) from generate_series(4, 6) v;
insert into public.month_votes (month, target_id) select '2020-03-01', pg_temp.p(1) from generate_series(1, 3);

select ok(not has_function_privilege('authenticated', 'public.open_month_poll(date,timestamptz)', 'execute')
          and not has_function_privilege('authenticated', 'public.submit_month_vote(date,uuid,text)', 'execute')
          and not has_function_privilege('authenticated', 'public.press_month_extra()', 'execute')
          and not has_function_privilege('anon', 'public.month_winners()', 'execute'), 'permisos');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9140000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.submit_month_vote('2020-03-01', 'b9140000-0000-0000-0000-000000000002')$$, '42501', null, 'votar: 42501');
select is((select votes::int from public.month_results('2020-03-01')), 3, 'el histórico sigue legible');
select lives_ok($$select public.press_issue(null)$$, 'la lectura de El Rajitas publica');
reset role;

select results_eq($$select month, state, serial, week_start from public.press_issues where month is not null order by month$$,
  $$values ('2020-03-01'::date, 'published', 1, '2020-03-30'::date), ('2020-04-01'::date, 'omitted', null::int, null::date)$$,
  'un especial para marzo; abril (anterior) sin edición');
select is((select n.event_key from public.press_issues i join public.press_issue_items it on it.issue_id = i.id and it.ord = 1
             join public.news n on n.id = it.news_id where i.month = '2020-03-01'), 'mensual:2020-03', 'portada: la noticia del mes');
select is((select count(*)::int from public.press_issue_items it join public.press_issues i on i.id = it.issue_id
             join public.news n on n.id = it.news_id where n.event_key = 'mensual:2020-03' and i.issue_type = 'ordinaria'), 0,
  'no entra en ningún semanal');
update public.press_state set weekly_run = '-infinity' where id;
select public.press_weekly();
select is((select count(*)::int from public.press_issues where month = '2020-03-01'), 1, 'idempotente por mes');

select public.notif_derive_extra();
select public.notif_derive_extra();
select results_eq($$select count(*)::int, count(distinct player_id)::int from public.notifications where kind = 'mes_cerrado'$$,
  $$select count(*)::int, count(*)::int from public.players where active and user_id is not null and profile_completed$$,
  'mes_cerrado: uno por persona y mes');
select is((select count(*)::int from public.notifications n join public.press_issues i on i.id = n.ref_id
            where n.kind = 'prensa_edicion' and i.month is not null), 0, 'el especial no avisa además como edición');
select ok((select bool_and(public.notif_valid(n.kind, n.match_id, n.ref_id, n.player_id))
             from public.notifications n where n.kind = 'mes_cerrado'), 'aviso vigente');

set local role authenticated;
select is((select jsonb_array_length(awards) from public.month_winners() where month = '2020-03-01'), 2, 'month_winners: los dos principales');
select set_config('request.jwt.claims', '{"sub":"a9140000-0000-0000-0000-000000000099","role":"authenticated"}', true);
select is_empty($$select * from public.month_winners()$$, 'no miembro: nada');

select * from finish();
rollback;
