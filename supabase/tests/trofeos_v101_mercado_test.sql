begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

-- 0087: trofeos de mercado y Club 27. 12 partidos de 2001 sin votos, todos juegan todos (sin -3 €).
-- Movimientos usados: chilena +15, asistencia +0,2, roja sin motivo -7, roja por hablar -10,
-- amarilla -1, amarilla por hablar -2, doble amarilla -5. El valor se comprueba con market_ledger.
delete from public.matches;
insert into auth.users (id, email)
select ('a8770000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'mk' || n || '@rajitapp.vercel.app' from generate_series(1, 15) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at)
select ('b8770000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('a8770000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       'mk' || n, 'MK' || n, '{MC}'::public.player_position[], 'x/a.png', true, '2000-01-01'
  from generate_series(1, 15) n;
-- El resto de jugadores de la BD (si los hay) no influye en Florentino / La gran estafa.
update public.players set active = false where id::text not like 'b8770000-%';
insert into public.matches (id, played_on, opponent, jornada, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c8770000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, make_date(2001, 1, n), 'R' || n, 900 + n, true, true,
       30, 1, now() - interval '1 day', 'b8770000-0000-0000-0000-000000000001'
  from generate_series(1, 12) n;
insert into public.attendance (match_id, player_id, role)
select ('c8770000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('b8770000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid, 'played'
  from generate_series(1, 12) n, generate_series(1, 15) p;

-- (partido, jugador, chilenas, asistencias, amarillas, amarillas por hablar, roja, motivo).
create temp table fx (m int, p int, bk int, a int, y int, yt int, red boolean, rr text);
insert into fx values
  -- p1 150 (+45 +5); p2 149 (+45 +4).
  (1,1,3,25,0,0,false,null), (1,2,3,20,0,0,false,null),
  -- p5 +24 en 2 filas (124); p6 +25 (125).
  (1,5,1,30,0,0,false,null), (2,5,0,15,0,0,false,null),
  (1,6,1,30,0,0,false,null), (2,6,0,20,0,0,false,null),
  -- p7 -24 en 5 filas (76); p8 -25 (75).
  (1,7,0,0,0,0,true,null), (2,7,0,0,0,0,true,null), (3,7,0,0,0,0,true,null), (4,7,0,0,1,1,false,null), (5,7,0,0,1,0,false,null),
  (1,8,0,0,0,0,true,null), (2,8,0,0,0,0,true,null), (3,8,0,0,0,0,true,null), (4,8,0,0,1,1,false,null), (5,8,0,0,1,1,false,null),
  -- p9 mínimo 50: 5 rojas (-35) y 3 dobles amarillas (-15).
  (1,9,0,0,0,0,true,null), (2,9,0,0,0,0,true,null), (3,9,0,0,0,0,true,null), (4,9,0,0,0,0,true,null), (5,9,0,0,0,0,true,null),
  (6,9,0,0,2,0,false,null), (7,9,0,0,2,0,false,null), (8,9,0,0,2,0,false,null),
  -- p10 23: 10 rojas, hablar, doble amarilla.
  (11,10,0,0,1,1,false,null), (12,10,0,0,2,0,false,null),
  -- p11 0 (12 rojas por hablar); p12 10 (9 rojas por patada).
  -- p13 40 tras 6 rojas por hablar y vuelve a 100 con 4 chilenas; p14 baja solo a 50.
  (7,13,4,0,0,0,false,null), (6,14,4,0,0,0,false,null),
  -- p15 250 (10 chilenas).
  (1,15,10,0,0,0,false,null);
-- p3 27: 10 rojas, amarilla, hablar; p4 26: 10 rojas, hablar, hablar.
insert into fx select n, p, 0, 0, 0, 0, true, null from generate_series(1, 10) n, (values (3), (4), (10)) v(p);
insert into fx values (11,3,0,0,1,0,false,null), (12,3,0,0,1,1,false,null), (11,4,0,0,1,1,false,null), (12,4,0,0,1,1,false,null);
insert into fx select n, 11, 0, 0, 0, 0, true, 'hablar' from generate_series(1, 12) n;
insert into fx select n, 12, 0, 0, 0, 0, true, 'hablar' from generate_series(1, 9) n;
insert into fx select n, 13, 0, 0, 0, 0, true, 'hablar' from generate_series(1, 6) n;
insert into fx select n, 14, 0, 0, 0, 0, true, 'hablar' from generate_series(1, 5) n;
insert into public.match_reports (match_id, player_id, goals, bicycle_goals, assists, yellow_cards, yellow_talk, red_card, red_reason)
select ('c8770000-0000-0000-0000-' || lpad(fx.m::text, 12, '0'))::uuid, ('b8770000-0000-0000-0000-' || lpad(fx.p::text, 12, '0'))::uuid,
       fx.bk, fx.bk, fx.a, fx.y, fx.yt, fx.red, fx.rr
  from fx;

-- Valores finales (y mínimos) comprobados con market_ledger antes de afirmar trofeos.
create temp table lg as
select right(l.player_id::text, 2)::int p, l.value_after v from public.market_ledger(null) l where l.player_id::text like 'b8770000-%';
select is((select string_agg(p || ':' || mx || '/' || mn, ' ' order by p) from (select p, max(v)::int mx, min(v)::int mn from lg group by p) x),
  '1:150/150 2:149/149 3:93/27 4:93/26 5:124/121 6:125/121 7:93/76 8:93/75 9:93/50 10:93/23 11:90/0 12:90/10 13:100/40 14:110/50 15:250/250',
  'valores del ledger (máximo/mínimo)');

create temp table ts as
select p.n, t.key, t.ok from generate_series(1, 15) p(n),
       lateral public.trophy_status_v2(('b8770000-0000-0000-0000-' || lpad(p.n::text, 12, '0'))::uuid) t;
create function pg_temp.t(p int, k text) returns boolean language sql as $f$ select ok from ts where n = p and key = k $f$;

select ok(pg_temp.t(1, 'nuevo_messi'), 'nuevo Messi: 150');
select ok(not pg_temp.t(2, 'nuevo_messi'), 'nuevo Messi: 149 no');
select ok(pg_temp.t(15, 'clausula_antijeques'), 'cláusula antijeques: 250');
select ok(not pg_temp.t(1, 'clausula_antijeques'), 'cláusula antijeques: 150 no');
select ok(pg_temp.t(15, 'fichaje_del_siglo'), 'fichaje del siglo: 250');
select ok(not pg_temp.t(1, 'fichaje_del_siglo'), 'fichaje del siglo: 150 no');
select ok(pg_temp.t(3, 'black_friday'), 'Black Friday: 27');
select ok(not pg_temp.t(9, 'black_friday'), 'Black Friday: 50 no');
select ok(pg_temp.t(10, 'producto_descatalogado'), 'descatalogado: 23');
select ok(not pg_temp.t(4, 'producto_descatalogado'), 'descatalogado: 26 no');
select ok(pg_temp.t(11, 'wallapop'), 'Wallapop: 0');
select ok(not pg_temp.t(12, 'wallapop'), 'Wallapop: 10 no');
select ok(pg_temp.t(11, 'activo_toxico'), 'activo tóxico: 0');
select ok(not pg_temp.t(12, 'activo_toxico'), 'activo tóxico: 10 no');
select ok(pg_temp.t(13, 'todo_a_cien'), 'todo a cien: 40 -> 100');
select ok(not pg_temp.t(14, 'todo_a_cien'), 'todo a cien: 50 -> 110 no');
select ok(pg_temp.t(6, 'el_bitcoin'), 'Bitcoin: +25 en 5 filas');
select ok(not pg_temp.t(5, 'el_bitcoin'), 'Bitcoin: +24 no');
select ok(pg_temp.t(8, 'lehman_brothers'), 'Lehman: -25 en 5 filas');
select ok(not pg_temp.t(7, 'lehman_brothers'), 'Lehman: -24 no');
select ok(pg_temp.t(3, 'club_27'), 'Club 27: 27 €');
select ok(not pg_temp.t(4, 'club_27'), 'Club 27: 26 € no');
select ok(pg_temp.t(15, 'florentino_perez'), 'Florentino: el más valioso al acabar');
select ok(not pg_temp.t(1, 'florentino_perez'), 'Florentino: 150 no');
select ok(pg_temp.t(11, 'la_gran_estafa'), 'gran estafa: el menos valioso al acabar');
select ok(not pg_temp.t(12, 'la_gran_estafa'), 'gran estafa: 10 no');

-- Un perfil pendiente (sin cuenta) con más valor (256) no le quita Florentino al de 250.
insert into public.players (id, username, display_name, pending, created_at)
values ('b8770000-0000-0000-0000-000000000099', 'pend_mk99abcdef', 'Pend', true, '2000-01-01');
insert into public.attendance (match_id, player_id, role)
select ('c8770000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'b8770000-0000-0000-0000-000000000099', 'played' from generate_series(1, 12) n;
insert into public.match_reports (match_id, player_id, goals, bicycle_goals, assists)
values ('c8770000-0000-0000-0000-000000000001', 'b8770000-0000-0000-0000-000000000099', 10, 10, 30);
select is((select max(value_after)::int from public.market_ledger(null) where player_id = 'b8770000-0000-0000-0000-000000000099'), 256, 'el pendiente vale 256');
select ok((select ok from public.trophy_status_v2('b8770000-0000-0000-0000-000000000015') where key = 'florentino_perez'),
  'Florentino: el pendiente no cuenta');

-- Con un partido sin terminar no ha acabado la temporada.
insert into public.matches (id, played_on, opponent, jornada, published, finished, voting_closes_at, created_by)
values ('c8770000-0000-0000-0000-000000000099', '2001-12-31', 'RX', 999, true, false, now() + interval '1 day', 'b8770000-0000-0000-0000-000000000001');
select ok(not (select ok from public.trophy_status_v2('b8770000-0000-0000-0000-000000000015') where key = 'florentino_perez'),
  'Florentino: sin fin de temporada no');
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v2(uuid)', 'execute'), 'v2 interna');

select * from finish();
rollback;
