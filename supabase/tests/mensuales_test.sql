begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

-- 0099 RajitAwards del mes. Feb-2020: F1, F2 (p1 nota 6). Mar-2020: M1-M3 terminados + M4 cancelado.
-- p1 juega M1-M3 (8, MVP en M1 y M2, chapa mago x3 en M1, 2 goles en M1); p2 M1-M2 (6, escopeta x3 en M2);
-- p3 M1 (9) y M2 (solo 2 notas: sin k). May-2020: p4 y p5 idénticos (empate). Dic-2020: 31/12 con votación abierta.
delete from public.matches;
insert into auth.users (id, email)
select ('a9900000-0000-0000-0000-00000000000' || n)::uuid, 'me' || n || '@rajitapp.vercel.app' from generate_series(1, 6) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b9900000-0000-0000-0000-00000000000' || n)::uuid, ('a9900000-0000-0000-0000-00000000000' || n)::uuid,
       'me' || n, 'ME' || n, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 6) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, cancelled, goals_for, goals_against, voting_closes_at, created_by)
select ('c9900000-0000-0000-0000-0000000000' || id)::uuid, d::date, '00:00', 'Mes' || id, true, f, c, 3, 0, v,
       'b9900000-0000-0000-0000-000000000001'
  from (values ('01', '2020-02-10', true, false, now() - interval '1 day'),
               ('02', '2020-02-20', true, false, now() - interval '1 day'),
               ('11', '2020-03-05', true, false, now() - interval '1 day'),
               ('12', '2020-03-12', true, false, now() - interval '1 day'),
               ('13', '2020-03-19', true, false, now() - interval '1 day'),
               ('14', '2020-03-26', false, true, now() - interval '1 day'),
               ('21', '2020-05-05', true, false, now() - interval '1 day'),
               ('22', '2020-05-12', true, false, now() - interval '1 day'),
               ('31', '2020-12-31', true, false, now() + interval '1 day')) x(id, d, f, c, v);
create function pg_temp.m(id text) returns uuid language sql as $$ select ('c9900000-0000-0000-0000-0000000000' || id)::uuid $$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9900000-0000-0000-0000-00000000000' || n)::uuid $$;

insert into public.attendance (match_id, player_id, role)
select pg_temp.m(x.m), pg_temp.p(x.p), 'played'
  from (values ('01', 1), ('02', 1), ('11', 1), ('12', 1), ('13', 1), ('11', 2), ('12', 2), ('11', 3), ('12', 3),
               ('21', 4), ('22', 4), ('21', 5), ('22', 5)) x(m, p);
insert into public.ballots (match_id, voter_id)
select pg_temp.m(m), pg_temp.p(v) from unnest(array['01', '02', '11', '12', '13']) m, generate_series(4, 6) v
union all
select pg_temp.m(m), pg_temp.p(v) from unnest(array['21', '22']) m, generate_series(1, 3) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(x.m), pg_temp.p(x.p), 'player', x.s, x.b::text[]
  from (values ('01', 1, 6, '{}'), ('02', 1, 6, '{}'), ('11', 1, 8, '{mago}'), ('12', 1, 8, '{}'), ('13', 1, 8, '{}'),
               ('11', 2, 6, '{}'), ('12', 2, 6, '{escopeta}'), ('11', 3, 9, '{}'),
               ('21', 4, 7, '{}'), ('22', 4, 7, '{}'), ('21', 5, 7, '{}'), ('22', 5, 7, '{}')) x(m, p, s, b),
       generate_series(1, 3) v;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.m('12'), pg_temp.p(3), 'player', 9 from generate_series(1, 2);  -- 2 notas: sin k
insert into public.award_votes (match_id, award, target_id)
values (pg_temp.m('11'), 'mvp', pg_temp.p(1)), (pg_temp.m('12'), 'mvp', pg_temp.p(1));
insert into public.match_reports (match_id, player_id, goals) values (pg_temp.m('11'), pg_temp.p(1), 2);

select set_config('request.jwt.claims', '{"sub":"a9900000-0000-0000-0000-000000000006","role":"authenticated"}', true);

-- global_score
create temp table gs as select * from public.global_score('2020-03-01', '2020-03-31');
select is((select round(n, 3) from gs where player_id = pg_temp.p(1)), 83.333, 'N = 100(8+2)/12');
select is((select round(p, 3) from gs where player_id = pg_temp.p(1)), 83.333, 'P = 50 + 50(3·2 MVP)/(3·3)');
select is((select round(c, 3) from gs where player_id = pg_temp.p(1)), 55.556, 'C = 50 + 50·3/(3·9)');
select is((select round(s, 3) from gs where player_id = pg_temp.p(1)), 79.167, 'S = .60N + .25P + .15C');
select is((select round(s, 3) from gs where player_id = pg_temp.p(2)), 58.750, 'S p2 con 3 chapas negativas');
select is((select matches from gs where player_id = pg_temp.p(3)), 1, 'objetivo con 2 valoraciones excluido');

create temp table ma as select public.month_awards('2020-03-01') j;
create function pg_temp.aw(k text) returns jsonb language sql as $$
  select a from ma, jsonb_array_elements(ma.j->'awards') a where a->>'key' = k $$;
create function pg_temp.who(k text) returns text language sql as $$
  select string_agg(h->>'display_name', ',' order by h->>'display_name') from jsonb_array_elements(pg_temp.aw(k)->'holders') h $$;

select is((select j->>'status' from ma), 'final', 'marzo cerrado: definitivo');
select is((select (j->>'team_matches')::int || '/' || (j->>'pending') from ma), '3/0', 'cancelado fuera de team y pend');
select is((select (j->>'min_matches')::int from ma), 2, 'mínimo = max(2, ceil(3·0,5))');
select is(pg_temp.who('mejor_puntuacion'), 'ME1', 'mejor puntuación');
select is(round((pg_temp.aw('mejor_puntuacion')->>'value')::numeric, 3), 79.167, 'valor = S');
select is(pg_temp.who('paquete'), 'ME2', 'paquete');
select is(pg_temp.who('bota') || ':' || (pg_temp.aw('bota')->>'value'), 'ME1:2', 'bota');
select is(pg_temp.who('rey'), 'ME1', 'rey');
select is(pg_temp.who('francotirador'), 'ME2', 'francotirador desde badge_rows');
select is(pg_temp.who('regular'), 'ME1,ME2', 'empate exacto: compartido');
select is(pg_temp.who('revelacion'), 'ME1', 'revelación: febrero 6 -> marzo 8');
select is(pg_temp.aw('decepcion'), null, 'sin empeora: sin decepción');
select is(pg_temp.aw('dandy'), null, 'acumulativo a 0: desierto');
select ok(coalesce((pg_temp.aw('pelotazo')->>'value')::numeric > 0, true)
      and coalesce((pg_temp.aw('crack')->>'value')::numeric < 0, true), 'pelotazo > 0 y crack < 0');
select is((select j->'badges'->'positive'->>'key' || '/' || (j->'badges'->'negative'->>'key') from ma), 'mago/escopeta', 'chapas protagonistas');
select ok(not (select r->>'eligible' from ma, jsonb_array_elements(ma.j->'race') r where r->>'display_name' = 'ME3')::boolean,
          'ME3 con 1 PJ no elegible');
select ok((select array_agg(k order by k) from ma, jsonb_object_keys(ma.j) k)
          = '{awards,badges,min_matches,month,pending,race,status,team_matches}'
      and (select array_agg(k order by k) from jsonb_object_keys(pg_temp.aw('bota')->'holders'->0) k) = '{avatar_path,display_name,player_id}',
          'salida sin ids de votos, comment_key ni nº de recibos');
select is(public.month_awards('2020-03-01'), (select j from ma), 'estable entre llamadas');

-- Empate total, mes vacío y 31/12 con votación abierta
select ok(not exists (select 1 from jsonb_array_elements(public.month_awards('2020-05-01')->'awards') a
                                                    where a->>'key' in ('mejor_puntuacion', 'paquete')), 'todos empatados: principales desiertos');
select is(public.month_awards('2020-01-01')->>'status', 'empty', 'mes sin partidos');
select is(public.month_awards('2020-12-01')->>'status' || '/' || jsonb_array_length(public.month_awards('2020-12-01')->'race'),
          'provisional/0', '31/12 con votación abierta: cuenta en diciembre, provisional y sin datos');

-- Inactivos fuera
update public.players set active = false where id = pg_temp.p(3);
select ok(not exists (select 1 from jsonb_array_elements(public.month_awards('2020-03-01')->'race') r where r->>'display_name' = 'ME3'),
          'inactivo fuera');

-- Permisos y anonimato
select ok(has_function_privilege('authenticated', 'public.month_awards(date)', 'execute')
      and not has_function_privilege('anon', 'public.month_awards(date)', 'execute')
      and not has_function_privilege('authenticated', 'public.global_score(date, date)', 'execute')
      and not has_function_privilege('authenticated', 'public.global_score_params()', 'execute')
      and not has_function_privilege('authenticated', 'public.month_params()', 'execute'), 'permisos');
select ok(strpos(d, 'public.ratings') = 0 and strpos(d, 'public.ballots') = 0 and strpos(d, 'public.award_votes') = 0
      and strpos(d, 'public.month_votes') = 0, 'sin lectura directa de tablas de voto')
  from (select pg_get_functiondef('public.month_awards(date)'::regprocedure) || pg_get_functiondef('public.global_score(date, date)'::regprocedure) d) x;
select set_config('request.jwt.claims', '{"sub":"a9900000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select is(public.month_awards('2020-03-01'), null, 'no miembro: null');

select * from finish();
rollback;
