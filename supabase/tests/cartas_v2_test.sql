begin;
create extension if not exists pgtap schema extensions;
select plan(105);

-- 0112 Cartas v2. p1 DEL (ejemplo §7.7), p2 POR, p3 admin, p4..p12 compañeros, p13 pendiente, u14 sin jugador.
-- M1/M2 antes de publicar (h = 6,5); M3 ejemplo; M4 sin nota (2 valoraciones); M5 sin p1; M6 MVP de enero.
insert into auth.users (id, email)
select ('a9412000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'cv' || n || '@rajitapp.vercel.app' from generate_series(1, 14) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, pending)
select ('b9412000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, case when n < 13 then ('a9412000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid end,
       'cv' || n, 'CV' || lpad(n::text, 2, '0'),
       (case n when 1 then '{DEL}' when 2 then '{POR}' else '{MC}' end)::public.player_position[], 'x/a.png', n < 13, n = 3, n = 13
  from generate_series(1, 13) n;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('b9412000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql as $$ select ('c9412000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', 'a9412000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'), 'role', 'authenticated')::text, true) $$;
create temp table cmp (k text primary key, id uuid);
create function pg_temp.c(p text default 'c1') returns uuid language sql as $$ select id from cmp where k = p $$;
create function pg_temp.vote(voter int, target int, a jsonb) returns void language plpgsql as $$
begin perform pg_temp.as_user(voter); perform public.card_vote(pg_temp.c(), pg_temp.p(target), a); end $$;
create function pg_temp.attrs(t int, p_ord int) returns jsonb language sql as $$
  select x.attrs from public.card_v2_rows() x where x.player_id = pg_temp.p(t) and x.ord = p_ord $$;

insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(i), i, d, '20:00', 'CV' || i, true, true, 2, 1, now() - interval '1 minute', pg_temp.p(3)
  from (values (1, date '2025-10-10'), (2, date '2025-10-20'), (3, date '2025-12-10'), (4, date '2025-12-20'),
               (5, date '2026-01-10'), (6, date '2026-01-15')) v(i, d);
insert into public.attendance (match_id, player_id, role, goalkeeper)
select pg_temp.m(i), pg_temp.p(p), 'played', false
  from (values (1, 1), (2, 1), (3, 1), (3, 2), (3, 4), (4, 1), (5, 4), (6, 1)) v(i, p);
insert into public.ballots (match_id, voter_id) select pg_temp.m(i), pg_temp.p(v) from generate_series(1, 6) i, generate_series(3, 12) v;
insert into public.ratings (match_id, target_id, kind, score, badges)
select pg_temp.m(1), pg_temp.p(1), 'player'::public.rating_kind, 6, '{}'::text[] from generate_series(1, 3)
union all select pg_temp.m(2), pg_temp.p(1), 'player', 7, '{}' from generate_series(1, 3)
-- M3: 8 nueves + 2 ochos (8,8); 5 papeletas con escopeta (TIR-), 4 con mago (REG+)
union all select pg_temp.m(3), pg_temp.p(1), 'player', case when i <= 8 then 9 else 8 end,
                 case when i <= 5 then '{escopeta}' when i <= 9 then '{mago}' else '{}' end::text[] from generate_series(1, 10) i
union all select pg_temp.m(3), pg_temp.p(2), 'player', 6, '{manos_hierro}' from generate_series(1, 3)
union all select pg_temp.m(3), pg_temp.p(4), 'player', 6, b::text[] from unnest(array['{equipo,arquitecto}', '{equipo,inofensivo}', '{}']) b
union all select pg_temp.m(4), pg_temp.p(1), 'player', 7, '{}' from generate_series(1, 2)
union all select pg_temp.m(5), pg_temp.p(4), 'player', 7, '{}' from generate_series(1, 3)
union all select pg_temp.m(6), pg_temp.p(1), 'player', 9, '{}' from generate_series(1, 3);
insert into public.award_votes (match_id, award, target_id)
select pg_temp.m(i), 'mvp', pg_temp.p(p) from (values (1, 1), (3, 1), (5, 4), (6, 1)) v(i, p), generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals, assists, bicycle_goals) values (pg_temp.m(3), pg_temp.p(1), 3, 1, 1);
insert into public.match_reports (match_id, player_id, goals, pen_scored) values (pg_temp.m(4), pg_temp.p(1), 1, 1);

-- 13. Esquema y permisos
select columns_are('public', 'card_votes', array['id', 'campaign_id', 'target_id', 'attrs'], 'card_votes sin votante ni fecha');
select columns_are('public', 'card_vote_receipts', array['campaign_id', 'voter_id', 'target_id'], 'card_vote_receipts solo recibo');
select is((select count(*)::int from pg_constraint c where c.contype = 'f'
            and ((c.conrelid = 'public.card_votes'::regclass and c.confrelid = 'public.card_vote_receipts'::regclass)
              or (c.conrelid = 'public.card_vote_receipts'::regclass and c.confrelid = 'public.card_votes'::regclass))), 0, 'sin FK voto-recibo');
select ok(not exists (select 1 from unnest(array['card_campaigns', 'card_campaign_targets', 'card_vote_receipts', 'card_votes',
                        'card_initial', 'card_positions', 'card_display']) t, unnest(array['anon', 'authenticated']) r
                      where has_table_privilege(r, 'public.' || t, 'select,insert,update,delete')), 'tablas sin privilegios');
select ok((select bool_and(relrowsecurity) from pg_class where relnamespace = 'public'::regnamespace and relname in ('card_campaigns',
           'card_campaign_targets', 'card_vote_receipts', 'card_votes', 'card_initial', 'card_positions', 'card_display')), 'RLS activo');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename like 'card\_%'), 0, 'sin políticas');
select ok(not exists (select 1 from unnest(array['public.card_badge_balance()', 'public.card_v2_rows()', 'public.card_series_v1()',
                        'public.card_activation()', 'public.card_campaign_compute(uuid)', 'public.card_winsor(numeric[], numeric)',
                        'public.card_pos(text)', 'public.card_step(numeric, jsonb)', 'public.card_mult(numeric, jsonb, int)',
                        'public.card_weighted(jsonb, text)', 'public.card_positions_log()', 'public.card_series()', 'public.card_params()',
                        'public.card_editions_from(jsonb)']) f
                      where has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute')), 'internas sin grant');
select ok(not exists (select 1 from unnest(array['public.card_campaign_create(text, uuid[], smallint, timestamptz)',
                        'public.card_campaign_session(uuid, text, timestamptz)', 'public.card_campaign_status(uuid)', 'public.my_card_campaign()',
                        'public.card_vote(uuid, uuid, jsonb)', 'public.set_card_display(text, uuid)', 'public.player_card(uuid)',
                        'public.card_album(uuid)']) f
                      where not has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute')), 'RPC solo authenticated');

-- 14. Sin campaña publicada: v1 intacta
select pg_temp.as_user(4);
select ok(public.card_activation() is null, 'sin campaña: v2 inactiva');
select is((select count(*)::int from (select * from public.card_series() except all select * from public.card_series_v1()) x)
        + (select count(*)::int from (select * from public.card_series_v1() except all select * from public.card_series()) y), 0, 'card_series = card_series_v1');
select is(public.player_card(pg_temp.p(1))->>'version', '1', 'player_card v1 + version 1');

-- 1. Winsorización
select is(round(public.card_winsor(array[20, 68, 70, 72, 75, 78, 99], 15), 6), 72.428571, 'ejemplo TIR 72,428571');
select is(round(public.card_winsor(array[20, 68, 70, 72, 75, 78, 99], 15)), 72::numeric, 'visible 72');
select is(public.card_winsor(array[50, 60, 70, 99], 15), 65::numeric, 'n par: mediana = media de centrales');
select is(public.card_winsor(array[30, 30, 30], 15), 30::numeric, 'todos en 30 -> 30 (no fuerza 60)');
select is(public.card_winsor('{}'::numeric[], 15), null, 'vacío -> null');

-- Campaña: creación
select pg_temp.as_user(4);
select throws_ok($$select public.card_campaign_create('initial')$$, '42501', null, 'crear: solo admin');
select pg_temp.as_user(3);
select throws_ok($$select public.card_campaign_create('initial', null, 2::smallint)$$, 'El mínimo debe estar entre 3 y 15.', 'mínimo 2 rechazado');
select throws_ok($$select public.card_campaign_create('recalibration')$$, 'La recalibración necesita jugadores.', 'recalibración sin jugadores');
insert into cmp select 'c1', public.card_campaign_create('initial', array(select pg_temp.p(n) from generate_series(1, 12) n));
select throws_ok($$select public.card_campaign_create('initial')$$, 'Ya hay una campaña de cartas en curso.', 'una campaña viva');
select is((select count(*)::int from public.card_campaign_targets where campaign_id = pg_temp.c()), 12, 'objetivos de la campaña');
select is((select family || position from public.card_campaign_targets where campaign_id = pg_temp.c() and player_id = pg_temp.p(2)), 'gkPOR', 'portero: familia gk');

-- 3. card_vote
select throws_ok($$select pg_temp.vote(4, 1, '{}')$$, 'La campaña no está abierta.', 'borrador: no se vota');
select pg_temp.as_user(3);
select throws_ok($$select public.card_campaign_session(pg_temp.c(), 'open', now() - interval '1 minute')$$, 'Indica un cierre futuro.', 'abrir exige cierre futuro');
select is(public.card_campaign_session(pg_temp.c(), 'open', now() + interval '1 day')->>'status', 'open', 'abierta');
select throws_ok($$select pg_temp.vote(1, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'No puedes valorarte a ti mismo.', 'autovoto');
select throws_ok($$select pg_temp.vote(4, 13, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Ese jugador no está en la campaña.', 'objetivo fuera');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1}')$$, 'Valoración no válida.', 'clave de menos');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1,"EST":1}')$$, 'Valoración no válida.', 'clave de más');
select throws_ok($$select pg_temp.vote(4, 2, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Valoración no válida.', 'claves de otra familia');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":100,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Valoración no válida.', '100');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":-1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Valoración no válida.', '-1');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":7.5,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Valoración no válida.', '7.5');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":"70","TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Valoración no válida.', 'texto');
select throws_ok($$select pg_temp.vote(14, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, '42501', null, 'no miembro');
update public.card_campaigns set closes_at = now() - interval '1 second' where id = pg_temp.c();
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'La campaña no está abierta.', 'vencida');
update public.card_campaigns set closes_at = now() + interval '1 day' where id = pg_temp.c();
-- p1: 10 votos idénticos (ejemplo DEL); p2: 5 votos; p5: RIT 4, TIR 3, PAS 2, REG 1, DEF 0, FIS 5 (uno con 0)
select pg_temp.vote(v, 1, '{"RIT":76,"TIR":85,"PAS":72,"REG":80,"DEF":54,"FIS":74}') from generate_series(3, 12) v;
select pg_temp.vote(v, 2, '{"EST":70,"PAR":70,"SAQ":70,"REF":70,"VEL":70,"POS":70}') from generate_series(3, 7) v;
select pg_temp.vote(6, 5, '{"RIT":60,"TIR":60,"PAS":60,"REG":60,"DEF":null,"FIS":60}');
select pg_temp.vote(7, 5, '{"RIT":60,"TIR":60,"PAS":60,"REG":null,"DEF":null,"FIS":60}');
select pg_temp.vote(8, 5, '{"RIT":60,"TIR":60,"PAS":null,"REG":null,"DEF":null,"FIS":60}');
select pg_temp.vote(9, 5, '{"RIT":60,"TIR":null,"PAS":null,"REG":null,"DEF":null,"FIS":60}');
select pg_temp.vote(10, 5, '{"RIT":null,"TIR":null,"PAS":null,"REG":null,"DEF":null,"FIS":0}');
select throws_ok($$select pg_temp.vote(4, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, '23505', null, 'duplicado 23505');
select ok(exists (select 1 from public.card_votes where target_id = pg_temp.p(5) and attrs->'FIS' = '0'::jsonb
                    and jsonb_typeof(attrs->'RIT') = 'null'), '0 distinto de «no sé»');

-- 4. Antes de publicar
select pg_temp.as_user(4);
select is(public.player_card(pg_temp.p(1))->>'version', '1', 'sin publicar: sin valores v2');
select pg_temp.as_user(3);
select is(jsonb_array_length(public.my_card_campaign()->'targets'), 11, 'my_card_campaign sin él mismo');
select ok((select bool_and((t->>'done')::boolean = (t->>'player_id')::uuid in (pg_temp.p(1), pg_temp.p(2)))
             from jsonb_array_elements(public.my_card_campaign()->'targets') t), 'done = progreso propio');
select is((select array_agg(k order by k) from jsonb_object_keys(public.card_campaign_status(pg_temp.c())) k),
          array['closes_at', 'id', 'kind', 'min_votes', 'short', 'status', 'targets'], 'status sin conteos ni medias');
select is(public.card_campaign_status(pg_temp.c())->'short', 'null'::jsonb, 'short solo tras cerrar');
select is(public.card_campaign_session(pg_temp.c(), 'close')->>'status', 'closed', 'cerrada');
select ok(not exists (select 1 from jsonb_array_elements(public.card_campaign_status(pg_temp.c())->'short') s
                       where (s->>'player_id')::uuid in (pg_temp.p(1), pg_temp.p(2))), 'short sin los completos');
select is((select s->'attrs' from jsonb_array_elements(public.card_campaign_status(pg_temp.c())->'short') s
            where (s->>'player_id')::uuid = pg_temp.p(5)), '["DEF", "PAS", "REG", "RIT", "TIR"]'::jsonb, 'short: atributos bajo mínimo');
select is(public.card_campaign_session(pg_temp.c(), 'reopen', now() + interval '1 day')->>'status', 'open', 'fase complementaria');
select throws_ok($$select pg_temp.vote(2, 1, '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}')$$, 'Ese jugador no está en la campaña.', 'complementaria: solo reabiertos');
select pg_temp.as_user(3);
select ok(not exists (select 1 from jsonb_array_elements(public.my_card_campaign()->'targets') t
                       where (t->>'player_id')::uuid = pg_temp.p(1)), 'complementaria: my_card_campaign solo reabiertos');
select public.card_campaign_session(pg_temp.c(), 'close');

-- 5. Publicar
select is(public.card_campaign_session(pg_temp.c(), 'publish')->>'status', 'published', 'publicada');
select is((select count(*)::int from public.card_votes where campaign_id = pg_temp.c())
        + (select count(*)::int from public.card_vote_receipts where campaign_id = pg_temp.c()), 0, 'publicar borra votos y recibos');
select throws_ok($$select public.card_campaign_session(pg_temp.c(), 'publish')$$, 'La campaña no está cerrada.', 'segundo publish');
insert into cmp select 'c2', public.card_campaign_create('recalibration', array[pg_temp.p(4)], 3::smallint);
select public.card_campaign_session(pg_temp.c('c2'), 'open', now() + interval '1 day');
select public.card_vote(pg_temp.c('c2'), pg_temp.p(4), '{"RIT":1,"TIR":1,"PAS":1,"REG":1,"DEF":1,"FIS":1}');
select is(public.card_campaign_session(pg_temp.c('c2'), 'cancel')->>'status', 'cancelled', 'mínimo 3 permitido; cancelada');
select is((select count(*)::int from public.card_votes where campaign_id = pg_temp.c('c2'))
        + (select count(*)::int from public.card_vote_receipts where campaign_id = pg_temp.c('c2')), 0, 'cancelar borra votos y recibos');
-- La publicación se sitúa entre M2 y M3.
update public.card_campaigns set published_at = '2025-11-15 12:00+01' where id = pg_temp.c();

-- 2. Estados por atributo
select is((select status from public.card_initial where campaign_id = pg_temp.c() and player_id = pg_temp.p(5)),
          '{"RIT":"provisional","TIR":"provisional","PAS":"none","REG":"none","DEF":"none","FIS":"ok"}'::jsonb, 'estados 0-2 none, 3-4 provisional, >=5 ok');
select ok((select attrs->'PAS' = 'null'::jsonb and attrs->'DEF' = 'null'::jsonb from public.card_initial
            where campaign_id = pg_temp.c() and player_id = pg_temp.p(5)), 'sin datos: null, no 60');
select pg_temp.as_user(4);
select is(public.player_card(pg_temp.p(5))->>'status', 'provisional', 'carta provisional');
select is(public.player_card(pg_temp.p(6))->>'status', 'sin_datos', 'sin votos: sin_datos');
select ok(public.player_card(pg_temp.p(6))->'overall' = 'null'::jsonb, 'sin_datos: overall null');
select ok(not (public.player_card(pg_temp.p(5)) ?| array['n_votes', 'votes', 'receipts', 'd', 'a']), 'player_card sin nº de votos ni d/a');

-- 6. Pesos y base
select ok((select bool_and(s = 1) from (select sum(w.value::text::numeric) s
             from jsonb_each(public.card_params()->'v2'->'weights') p, jsonb_each(p.value) w group by p.key) x), 'pesos suman 1');
create temp table vr as select * from public.card_v2_rows();
select is((select a from vr where player_id = pg_temp.p(1) and ord = 0), 78.25, 'A0 = 78,25 (DEL)');
select ok((select d = a and m = a from vr where player_id = pg_temp.p(1) and ord = 0), 'D0 = A0 = M0');
select is((select match_id from vr where player_id = pg_temp.p(1) and ord = 0), null, 'fila base sin partido');

-- 7. Ejemplo §7.7
select is((select h from vr where player_id = pg_temp.p(1) and ord = 1), 6.5, 'h = 6,5 (sin la nota actual)');
select is((select note from vr where player_id = pg_temp.p(1) and ord = 1), 8.8, 'nota 8,8');
select is((select array[(attrs->>'TIR')::numeric, (attrs->>'PAS')::numeric, (attrs->>'REG')::numeric, (attrs->>'RIT')::numeric]
             from vr where player_id = pg_temp.p(1) and ord = 1), array[85.10, 72.50, 80.9375, 76], 'TIR 85,10 PAS 72,50 REG 80,9375');
select is((select array[d, a, m] from vr where player_id = pg_temp.p(1) and ord = 1), array[81.25, 78.5225, 79.6135], 'D 81,25 A 78,5225 M 79,6135');
select is((select (e->>'overall')::numeric from jsonb_array_elements(public.player_card(pg_temp.p(1))->'history') e where (e->>'match_id')::uuid = pg_temp.m(3)), 79.6, 'historial con un decimal');
select is((select round(m) from vr where player_id = pg_temp.p(1) and ord = 1), 80::numeric, 'visible 80');

-- 8. Balance por papeleta
select ok(public.card_step(6.0 / 10, '[0.25,0.5,0.75]') = public.card_step(12.0 / 20, '[0.25,0.5,0.75]')
      and public.card_step(0.5, '[0.25,0.5,0.75]') = 2 and public.card_step(0.2499, '[0.25,0.5,0.75]') = 0, '6/10 = 12/20; límites exactos');
select is((select array[p, q, n] from public.card_badge_balance() where match_id = pg_temp.m(3) and target_id = pg_temp.p(4)
            and family = 'field' and attr = 'PAS'), array[1, 0, 3], 'dos chapas PAS en una papeleta = 1; +/- se compensan');
select ok(not exists (select 1 from public.card_badge_balance() where match_id = pg_temp.m(4)), 'balance solo con k');

-- 9. Límites y casos
select ok((select bool_and(abs((b.value->>'delta')::numeric) <= 3) from vr, jsonb_each(vr.breakdown) b
            where jsonb_typeof(b.value) = 'object'), '|delta| <= 3');
select ok((select bool_and(v::numeric between 0 and 99) from vr, jsonb_each_text(vr.attrs) e(k, v)), 'atributos en [0,99]');
select ok((select bool_and(abs((breakdown->>'dD')::int) <= 4) from vr where ord > 0), '|ΔD| <= 4');
select is((select array[(attrs->>'TIR')::numeric, d] from vr where player_id = pg_temp.p(1) and ord = 2), array[85.35, 81.25],
          'sin nota: D igual, multiplicador 1; penalti marcado no suma doble');
select is((select count(*)::int from vr where player_id = pg_temp.p(1)), 4, 'ausente: sin fila (base + M3, M4, M6)');
select is(pg_temp.attrs(2, 1), pg_temp.attrs(2, 0), 'portero jugando de campo: atributos sin cambio');

-- 10. Determinismo
select is((select jsonb_agg(to_jsonb(x) order by x.player_id, x.ord) from public.card_v2_rows() x),
          (select jsonb_agg(to_jsonb(x) order by x.player_id, x.ord) from vr x), 'determinista');

-- 11. Ediciones
create temp table ed as select * from public.card_editions_from(public.card_series_json());
select ok(exists (select 1 from ed where player_id = pg_temp.p(1) and edition = 'mvp' and match_id = pg_temp.m(1)), 'MVP legado conservado');
select ok(exists (select 1 from ed where player_id = pg_temp.p(1) and edition = 'mvp' and match_id = pg_temp.m(3)), 'TOTW con carta consolidada');
select ok(not exists (select 1 from ed where player_id = pg_temp.p(4) and edition = 'mvp' and match_id = pg_temp.m(5)), 'sin carta consolidada: sin TOTW');
select ok(exists (select 1 from ed where player_id = pg_temp.p(1) and edition = 'moments' and match_id = pg_temp.m(3)), 'Moments (chilena)');
select is((select array_agg(match_id) from ed where player_id = pg_temp.p(1) and edition = 'winter'), array[pg_temp.m(3)], 'una Winter por invierno');
select ok(not exists (select 1 from ed where match_id is null), 'fila base no rompe ediciones');
select is((select e->>'overall' from jsonb_array_elements(public.card_album(pg_temp.p(1))->'editions') e
            where e->>'edition' = 'mvp' and (e->>'match_id')::uuid = pg_temp.m(3)), '80', 'instantánea TOTW = 80 tras jugar más');
select is((select array[e->>'family', e->>'legacy'] from jsonb_array_elements(public.card_album(pg_temp.p(1))->'editions') e
            where e->>'edition' = 'mvp' and (e->>'match_id')::uuid = pg_temp.m(1)), array['fifa', 'true'], 'legado: carta anterior a v2');
select pg_temp.as_user(1);
select lives_ok($$select * from public.trophy_status_v4(pg_temp.p(1))$$, 'trofeos toleran la fila base');

-- 12. Carta visible
select throws_ok($$select public.set_card_display('mvp', pg_temp.m(5))$$, 'Esa carta no está en tu colección.', 'ajena o inexistente');
select throws_ok($$select public.set_card_display('xyz', pg_temp.m(3))$$, 'Esa carta no está en tu colección.', 'inexistente: mismo error');
select public.set_card_display('mvp', pg_temp.m(3));
select is(public.player_card()->'display'->>'match_id', pg_temp.m(3)::text, 'visible elegida; una edición posterior no la cambia');
select public.set_card_display(null);
select is(public.player_card()->'display', 'null'::jsonb, 'null -> base');
select public.set_card_display('mvp', pg_temp.m(3));
delete from public.award_votes where match_id = pg_temp.m(3);
select ok(public.player_card()->'display' = 'null'::jsonb and (public.player_card()->>'display_invalid')::boolean, 'invalidada: base + aviso al dueño');
select pg_temp.as_user(4);
select ok(not public.player_card(pg_temp.p(1)) ? 'display_invalid', 'otro jugador no ve display_invalid');
select throws_ok($$select public.set_card_display('mvp', pg_temp.m(3))$$, 'Esa carta no está en tu colección.', 'carta de otro: mismo error');

-- 10 (bis). Corrección: cambiar los goles de M3 recompone M4
update public.match_reports set goals = 1 where match_id = pg_temp.m(3) and player_id = pg_temp.p(1);
select ok((pg_temp.attrs(1, 2)->>'TIR')::numeric <> 85.35, 'corrección recompone los posteriores');

-- 0133: Headliners y Record Breaker. Sin campaña (v1) y sin los partidos anteriores, para partir de cero.
select ok((select bool_and(relrowsecurity) from pg_class where oid = 'private.edition_since'::regclass)
  and not exists (select 1 from pg_policies where tablename = 'edition_since')
  and not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r
                   where has_table_privilege(r, 'private.edition_since', 'select,insert,update,delete')), 'corte sin políticas ni grants');
update public.card_campaigns set status = 'cancelled' where true;
update public.matches set published = false where true;
insert into auth.users (id, email)
select ('a9412000-0000-0000-0000-0000000000' || n)::uuid, 'cv' || n || '@rajitapp.vercel.app' from generate_series(21, 23) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.p(n), ('a9412000-0000-0000-0000-0000000000' || n)::uuid, 'cv' || n, 'CV' || n, '{MC}', 'x/a.png', true
  from generate_series(21, 23) n;
insert into public.matches (id, jornada, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select pg_temp.m(20 + i), 20 + i, date '2026-12-31' + i, '20:00', 'ED' || i, true, true, 9, 1, now() - interval '1 minute', pg_temp.p(3)
  from generate_series(1, 5) i;
create temp table n133 as
select pg_temp.m(20 + i) m, pg_temp.p(p) p, s from (values
  (1, 21, 8), (2, 21, 8), (3, 21, 8), (4, 21, 8),
  (1, 22, 7.5), (2, 22, 7.5), (3, 22, 8.5), (4, 22, 6), (5, 22, 8),
  (1, 23, 8), (2, 23, 8), (3, 23, 7), (4, 23, 8), (5, 23, 8)) v(i, p, s);
insert into public.attendance (match_id, player_id, role, goalkeeper) select m, p, 'played', false from n133;
insert into public.ballots (match_id, voter_id) select pg_temp.m(20 + i), pg_temp.p(v) from generate_series(1, 5) i, generate_series(3, 5) v;
insert into public.ratings (match_id, target_id, kind, score, badges) select m, p, 'player', s, '{}' from n133, generate_series(1, 3);
insert into public.match_reports (match_id, player_id, goals, assists)
select pg_temp.m(20 + i), pg_temp.p(p), g, a from (values (1, 21, 2, 0), (2, 22, 2, 0), (3, 21, 3, 0), (4, 23, 0, 1), (5, 22, 4, 0)) v(i, p, g, a);
update private.edition_since set since = '2027-01-01' where true;
select pg_temp.as_user(4);
create function pg_temp.eds(e text) returns text language sql as $$
  select coalesce(string_agg(right(x.player_id::text, 2) || '@' || right(x.match_id::text, 2), ',' order by x.player_id, x.match_id), '')
    from public.card_editions_from(public.card_series_json()) x where x.edition = e $$;
select is(pg_temp.eds('headliners'), '21@23', 'Headliners: con 3 (no con 2), 4.º no duplica, media 7,83 no, nota 7 corta la racha');
select is(pg_temp.eds('record_breaker'), '21@23,22@23,22@25', 'Record: goles y nota; empate y primer registro no; el superado se conserva');
update public.ratings set score = 7.5 where match_id = pg_temp.m(23) and target_id = pg_temp.p(21);
select is(pg_temp.eds('headliners'), '', 'media 7,83: sin carta');
update public.ratings set score = 8.5 where match_id = pg_temp.m(23) and target_id = pg_temp.p(21);
update private.edition_since set since = '2027-01-04' where true;
select is(pg_temp.eds('headliners'), '', 'antes del corte: nada (ni con el 4.º partido de la racha)');
select is(pg_temp.eds('record_breaker'), '22@25', 'antes del corte no hay récords');
update private.edition_since set since = '2027-01-03' where true;
select is(pg_temp.eds('headliners'), '21@23', 'el día del corte cuenta, aunque la racha empezara antes');
select ok(public.card_album(pg_temp.p(21))->'editions' @> '[{"edition":"headliners","family":"fifa"},{"edition":"record_breaker","family":"fifa"}]', 'en el álbum, familia FIFA');

select * from finish();
rollback;
