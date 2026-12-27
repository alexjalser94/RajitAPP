begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0169: lotes de votos liquidados. Un voto tardío nunca se abona suelto, tampoco tras un lote vacío o solo de arrastrados.
select ok(c.relrowsecurity and not has_table_privilege(r, c.oid, 'select, insert, update, delete')
          and not exists (select 1 from pg_policy p where p.polrelid = c.oid), 'xp_vote_lots: RLS, sin políticas ni grants a ' || r)
  from pg_class c, unnest(array['anon', 'authenticated']) r where c.oid = 'public.xp_vote_lots'::regclass;
select ok(not has_function_privilege(r, 'public.xp_vote_lots_pending()', 'execute'), 'xp_vote_lots_pending sin grant a ' || r)
  from unnest(array['anon', 'authenticated']) r;
select ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p where p.oid = 'public.xp_vote_lots_pending()'::regprocedure),
          'definer y search_path vacío');

delete from public.matches where id is not null;
delete from public.seasons where id is not null;
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values
  (971, '2001/02', '2001-07-01', '2002-06-30'), (972, '2002/03', '2002-07-01', '2003-06-30'), (973, '2003/04', '2003-07-01', current_date + 10);
create function pg_temp.pl(i int) returns uuid language sql immutable as $$ select ('b1690000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.mt(i int) returns uuid language sql immutable as $$ select ('c1690000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
insert into auth.users (id, email) select ('a1690000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x169' || i || '@rajitapp.vercel.app' from generate_series(1, 4) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.pl(i), ('a1690000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'x169_' || i, 'X169 ' || i, '{MC}'::public.player_position[], 'x/a.png', true
  from generate_series(1, 4) i;
create function pg_temp.partido(i int, d date, fin boolean default true) returns void language sql as $$
  insert into public.matches (id, opponent, played_on, goals_for, goals_against, voting_closes_at, published, finished)
  values (pg_temp.mt(i), 'Rival', d, 1, 1, now() - interval '5 days', true, fin) $$;
create function pg_temp.sync() returns void language sql as $$
  update public.xp_state set at = '-infinity' where id;
  select public.xp_sync() $$;
-- 'jugador:partido:temporada del lote' de cada voto abonado.
create function pg_temp.votos() returns text language sql as $$
  select coalesce(string_agg(right(x.player_id::text, 1) || ':' || right(x.match_id::text, 1) || ':' || x.season_id, ' ' order by x.match_id, x.player_id), '')
    from public.xp_entries x where x.rule = 'xp_vote' and x.voided_at is null and x.player_id in (select pg_temp.pl(i) from generate_series(1, 4) i) $$;
create function pg_temp.lotes() returns text language sql as $$
  select coalesce(string_agg(season_id::text, ' ' order by season_id), '') from public.xp_vote_lots $$;
select set_config('request.jwt.claims', '{"sub":"a1690000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- 971 bloqueada por el partido 3; 972 acaba sin votos propios y arrastra los del 1.
select pg_temp.partido(1, '2001-09-01'), pg_temp.partido(2, '2002-09-01'), pg_temp.partido(3, '2001-10-01', false);
insert into public.ballots (match_id, voter_id) select pg_temp.mt(1), pg_temp.pl(i) from generate_series(1, 3) i;
select pg_temp.sync();
select is(pg_temp.votos(), '1:1:972 2:1:972 3:1:972', 'el lote de 972 solo lleva votos arrastrados');
select is(pg_temp.lotes(), '972', 'y queda registrado');

insert into public.ballots (match_id, voter_id) values (pg_temp.mt(2), pg_temp.pl(4));
select pg_temp.sync();
select is(pg_temp.votos(), '1:1:972 2:1:972 3:1:972', 'voto tardío tras un lote solo de arrastrados: no sale suelto');
update public.matches set finished = true where id = pg_temp.mt(3);
insert into public.ballots (match_id, voter_id) values (pg_temp.mt(3), pg_temp.pl(4));
select pg_temp.sync();
select is(pg_temp.votos(), '1:1:972 2:1:972 3:1:972', 'ni el de una temporada anterior desbloqueada después del lote');
update public.seasons set ends_on = current_date - 5 where id = 973;
select pg_temp.sync();
select is(pg_temp.votos(), '1:1:972 2:1:972 3:1:972 4:2:973 4:3:973', 'ambos van con el lote de la temporada siguiente');

-- Temporada sin votos: también se liquida.
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (974, '2004/05', current_date - 4, current_date - 3);
create temp table antes as select pg_temp.votos() v;
select pg_temp.sync();
select is(pg_temp.lotes(), '972 973 974', 'temporada sin votos: lote registrado');
select pg_temp.partido(4, current_date - 4);
insert into public.ballots (match_id, voter_id) values (pg_temp.mt(4), pg_temp.pl(4));
select pg_temp.sync();
select is(pg_temp.votos(), (select v from antes), 'voto tardío tras un lote vacío: no sale suelto');
insert into public.seasons (id, label, starts_on, ends_on) overriding system value values (975, '2005/06', current_date - 2, current_date - 1);
select pg_temp.sync();
select is(pg_temp.votos(), (select v from antes) || ' 4:4:975', 'se abona con el lote siguiente');

select * from finish();
rollback;
