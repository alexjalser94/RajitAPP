begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0164: la sala de rajadas. Notas y reacciones escritas a mano: se prueba el congelado, quién gana y qué se ve.
select is((select count(*)::int from public.trophies where sort between 412 and 428 and key like 'raj\_%' and secret and not colon and not private
             and not revocable and not negative and mode <> 'unique' and xp_policy = 'VOTING_MANIPULATION_ZERO'), 17, '17 trofeos');

-- Anonimato y permisos.
select columns_are('public', 'comment_awards', array['comment_key', 'match_id', 'target_id', 'n', 'by_emoji', 'audience', 'backfill', 'frozen_at'],
  'solo recuentos: ni texto, ni autor, ni quién reacciona');
select ok((select relrowsecurity from pg_class where oid = 'public.comment_awards'::regclass)
          and not exists (select 1 from pg_policy where polrelid = 'public.comment_awards'::regclass)
          and not exists (select 1 from unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) p
                           where has_table_privilege(r, 'public.comment_awards', p)), 'RLS sin políticas ni grants');
select ok(not has_function_privilege('anon', f, 'execute') and not has_function_privilege('authenticated', f, 'execute'), f || ' interna')
  from unnest(array['public.rajadas_freeze()', 'public.trophy_occ_rajadas(uuid)', 'public.trophy_status_rajadas(uuid)']) f;
select ok(not has_function_privilege('anon', 'public.match_top_comment(uuid)', 'execute')
          and has_function_privilege('authenticated', 'public.match_top_comment(uuid)', 'execute'), 'match_top_comment solo miembros');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.proconfig @> array['search_path=""']
             and p.proname in ('rajadas_freeze', 'trophy_occ_rajadas', 'trophy_status_rajadas', 'match_top_comment')), 4, 'definer y search_path vacío');

create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1640000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.ma(i int) returns uuid language sql immutable as $$ select ('c1640000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (981, '2001/02', current_date - 500, current_date - 200), (982, '2002/03', current_date - 199, current_date + 100);
insert into auth.users (id, email)
select ('a1640000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x164_' || i || '@rajitapp.vercel.app' from generate_series(1, 12) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1640000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x164_' || i, 'X164_' || i, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 12) i;

-- Partido con 3 recibos; juegan los 9 primeros.
create function pg_temp.mk(i int, d date, closes timestamptz default now() - interval '25 hours') returns void language sql as $$
  insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at, created_by)
  values (pg_temp.ma(i), d, '00:00', 'R164', true, true, closes, pg_temp.pl(1));
  insert into public.attendance (match_id, player_id, role) select pg_temp.ma(i), pg_temp.pl(p), 'played' from generate_series(1, 9) p;
  insert into public.ballots (match_id, voter_id) select pg_temp.ma(i), pg_temp.pl(p) from generate_series(1, 3) p $$;
-- k notas a un jugador, las c primeras con comentario 'm_p_j'.
create function pg_temp.rt(i int, p int, k int, c int) returns void language sql as $$
  insert into public.ratings (match_id, target_id, kind, score, comment)
  select pg_temp.ma(i), pg_temp.pl(p), 'player', 7, case when j <= c then i || '_' || p || '_' || j end from generate_series(1, k) j $$;
create function pg_temp.rx(t text, e text, a int, b int) returns void language sql as $$
  insert into public.comment_reactions (comment_key, player_id, emoji)
  select r.comment_key, pg_temp.pl(x), e from public.ratings r, generate_series(a, b) x where r.comment = t $$;
create function pg_temp.won(p int) returns text language sql as $$
  select coalesce(string_agg(substr(o.trophy_key, 5) || ':' || o.c, ' ' order by o.trophy_key), '')
    from (select trophy_key, count(*) c from public.trophy_occ_rajadas(pg_temp.pl(p)) group by trophy_key) o $$;
create function pg_temp.top(i int) returns text language sql as $$
  select string_agg(x->>'text', ' ' order by x->>'text') from jsonb_array_elements(public.match_top_comment(pg_temp.ma(i))) x $$;

-- M1: umbrales por comentario. Van 9 jugadores: audience 9.
select pg_temp.mk(1, current_date - 3);
select pg_temp.rt(1, 1, 4, 2), pg_temp.rt(1, 2, 4, 1), pg_temp.rt(1, 3, 4, 1), pg_temp.rt(1, 4, 2, 2), pg_temp.rt(1, 5, 4, 1), pg_temp.rt(1, 6, 8, 8);
select pg_temp.rx('1_1_1', 'haha', 1, 10), pg_temp.rx('1_1_2', 'haha', 1, 6);
select pg_temp.rx('1_2_1', 'haha', 1, 5);
select pg_temp.rx('1_3_1', 'like', 1, 3), pg_temp.rx('1_3_1', 'clap', 4, 6), pg_temp.rx('1_3_1', 'skull', 7, 7), pg_temp.rx('1_3_1', 'wow', 8, 8);
select pg_temp.rx('1_4_1', 'haha', 1, 12);
select pg_temp.rx('1_5_1', 'fire', 1, 6);
select throws_ok($$select pg_temp.rx('1_5_1', 'haha', 1, 1)$$, '23505', null, 'una persona no suma dos veces');

-- Sin sesión de miembro, y antes de las 24 h o en vivo, nada.
select public.rajadas_freeze();
select is((select count(*)::int from public.comment_awards), 0, 'sin sesión no congela');
select set_config('request.jwt.claims', '{"sub":"a1640000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select pg_temp.mk(2, current_date - 1, now() - interval '23 hours'), pg_temp.mk(3, current_date, now() + interval '1 day');
select pg_temp.rt(2, 7, 4, 1), pg_temp.rt(3, 7, 9, 9);
select pg_temp.rx('2_7_1', 'haha', 1, 8), pg_temp.rx('3_7_1', 'haha', 1, 8);
select is(pg_temp.won(1), '', 'sin congelar no hay premio');
select public.rajadas_freeze();
select is((select count(*)::int from public.comment_awards where match_id <> pg_temp.ma(1)), 0, 'ni en vivo ni antes de 24 h');
select is((select count(*)::int from public.comment_awards where target_id = pg_temp.pl(4)), 0, 'menos de 3 notas: no se congela');
select is(pg_temp.won(7), '', 'vivo = nada, tampoco por comentarios recibidos');
select is(public.match_top_comment(pg_temp.ma(3)), null, 'vivo: sin rajada');

select is(pg_temp.won(1), 'jornada:1 risa:2 unanime:1 viral:1', '10 y 6 risas = una cada comentario');
select is(pg_temp.won(2), '', '5 risas no llegan');
select is(pg_temp.won(3), 'amen:1 variedad:1 viral:1', '4 emojis; calavera y asombro no son positivos');
select is(pg_temp.won(4), '', 'comentarios no visibles: nada');
select is(pg_temp.won(5), 'fuego:1', 'fuego');
select is(pg_temp.won(6), 'boca:1 centro:1', '8 comentarios y el más comentado');
select is(pg_temp.top(1), '1_1_1', 'la rajada');
select is((select array_agg(k order by k) from jsonb_array_elements(public.match_top_comment(pg_temp.ma(1))) x, jsonb_object_keys(x) k),
  array['key', 'n', 'name', 'reactions', 'target_id', 'text'], 'sin autor, público ni recibos');
select ok(not exists (select 1 from public.trophy_occ_rajadas() o join public.ratings r on o.occ_key like '%' || r.comment_key || '%'), 'occ_key sin comment_key');

-- Congelado: repetir no cambia y lo posterior no cuenta.
select pg_temp.rx('1_2_1', 'haha', 6, 12);
select public.rajadas_freeze();
select is(pg_temp.won(2), '', 'reacción posterior no cambia el premio');
select is(pg_temp.top(1), '1_1_1', 'ni la rajada');

-- M4: empate entre dos comentarios del mismo y uno de otro. M5: dos del mismo, solos.
select pg_temp.mk(4, current_date - 4), pg_temp.mk(5, current_date - 5);
select pg_temp.rt(4, 8, 4, 2), pg_temp.rt(4, 9, 4, 1), pg_temp.rt(5, 8, 4, 2), pg_temp.rt(5, 9, 4, 1);
select pg_temp.rx(t, 'skull', 1, 4) from unnest(array['4_8_1', '4_8_2', '4_9_1', '5_8_1', '5_8_2']) t;
select pg_temp.rx('5_9_1', 'skull', 1, 3);
select public.rajadas_freeze();
select is(pg_temp.won(8), 'doble:1 jornada:2', 'dos primeros empatados = una jornada; doble solo sin tercero');
select is(pg_temp.won(9), 'jornada:1', 'el empate se comparte');
select is(pg_temp.top(4), '4_8_1 4_8_2 4_9_1', 'hasta 3 empatados');

-- Histórico: solo acumulados.
update public.comment_awards set backfill = true where match_id = pg_temp.ma(1);
select is(pg_temp.won(1), '', 'backfill no da premios por comentario ni jornada');
select is(public.match_top_comment(pg_temp.ma(1)), null, 'ni rajada');
update public.comment_awards set by_emoji = '{"haha": 51}', n = 1003 where comment_key = (select comment_key from public.ratings where comment = '1_1_1');
select is(pg_temp.won(1), 'comedia:2 influencer:2', 'bloques de 25 (51 + 6) y de 500');

-- Silencio administrativo: la ausencia no cuenta ni corta; un partido con 4 notas corta.
select pg_temp.mk(i, current_date - 30 + i) from generate_series(10, 14) i;
select pg_temp.rt(i, 7, 5, 0) from unnest(array[10, 12, 13]) i;
delete from public.ballots where match_id = pg_temp.ma(11); -- con recibos la alineación está congelada
delete from public.attendance where match_id = pg_temp.ma(11) and player_id = pg_temp.pl(7);
insert into public.ballots (match_id, voter_id) select pg_temp.ma(11), pg_temp.pl(p) from generate_series(1, 3) p;
select is(pg_temp.won(7), 'silencio:1', '3 propios seguidos con una ausencia en medio');
delete from public.ballots where match_id = pg_temp.ma(11);
insert into public.attendance (match_id, player_id, role) values (pg_temp.ma(11), pg_temp.pl(7), 'played');
insert into public.ballots (match_id, voter_id) select pg_temp.ma(11), pg_temp.pl(p) from generate_series(1, 3) p;
select pg_temp.rt(11, 7, 4, 0);
select is(pg_temp.won(7), '', 'un partido propio sin datos corta la racha');

-- Temporada y mes cerrados. Mientras quede un partido por congelar no se adjudica.
select pg_temp.mk(20, current_date - 300), pg_temp.mk(21, current_date - 300, now() - interval '2 hours');
select pg_temp.rt(20, 10, 12, 10), pg_temp.rt(20, 11, 4, 1), pg_temp.rt(20, 12, 4, 1);
select pg_temp.rx('20_11_1', 'wow', 1, 6), pg_temp.rx('20_12_1', 'wow', 1, 6);
select public.rajadas_freeze();
select is(pg_temp.won(10), 'boca:1 centro:1', 'temporada con un partido pendiente: aún no');
select is(pg_temp.won(11), 'jornada:1', 'mes pendiente: aún no');
update public.matches set voting_closes_at = now() - interval '25 hours' where id = pg_temp.ma(21);
select is(pg_temp.won(10), 'boca:1 centro:1 estado:1', 'Tema de Estado');
select is(pg_temp.won(11), 'hemeroteca:1 jornada:1 pulitzer:1', 'mes y temporada');
select is(pg_temp.won(12), pg_temp.won(11), 'el empate se comparte también en mes y temporada');

-- Concesión, reconciliación y vitrina ajena.
select public.trophies_sync(pg_temp.pl(11));
select is((select count(*)::int from public.trophy_occurrences where player_id = pg_temp.pl(11) and trophy_key like 'raj\_%' and occ_key <> 'legacy'), 3, 'obtenciones');
select is((select count(*)::int from public.trophy_showcase(pg_temp.pl(11)) where key like 'raj\_%' and descripcion = ''), 3, 'a terceros, sin la condición');

-- Borrar la valoración borra su recuento; sin sesión de miembro no se lee nada.
delete from public.matches where id = pg_temp.ma(20);
select is((select count(*)::int from public.comment_awards where match_id = pg_temp.ma(20)), 0, 'cascada');
select set_config('request.jwt.claims', '', true);
select is(public.match_top_comment(pg_temp.ma(4)), null, 'sin sesión, nada');
select is((select count(*)::int from public.trophy_occ_rajadas()), 0, 'sin sesión, sin obtenciones');

select * from finish();
rollback;
