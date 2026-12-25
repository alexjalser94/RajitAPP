begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- 0135 Jornada única por temporada.
delete from public.matches;
delete from public.seasons;
insert into auth.users (id, email) values ('a1350000-0000-0000-0000-000000000001', 'jt1@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
values ('b1350000-0000-0000-0000-000000000001', 'a1350000-0000-0000-0000-000000000001', 'jt1', 'JT1', '{MC}', 'x/a.png', true, true);
insert into public.seasons (label, starts_on, ends_on) values ('2001/02', '2001-08-01', '2002-06-30');

create function pg_temp.m(p_n int, p_j int, p_date date) returns void language sql as $f$
  insert into public.matches (id, played_on, opponent, jornada, voting_closes_at)
  values (('c1350000-0000-0000-0000-00000000000' || p_n)::uuid, p_date, 'R' || p_n, p_j, now())
$f$;

select lives_ok($$select pg_temp.m(1, 1, '2001-10-01')$$, 'J1');
select throws_ok($$select pg_temp.m(2, 1, '2002-10-01')$$, '23505', 'Ya existe un partido de la jornada 1 en esa temporada.',
  'con una sola temporada sigue siendo única, aunque la fecha pase del fin');
select lives_ok($$insert into public.seasons (label, starts_on, ends_on) values ('2002/03', '2002-08-01', '2003-06-30')$$, 'nueva temporada');
select lives_ok($$select pg_temp.m(2, 1, '2002-10-01')$$, 'J1 repetida en la temporada siguiente');
select throws_ok($$select pg_temp.m(3, 1, '2002-11-01')$$, '23505', null, 'duplicada dentro de la nueva');
select throws_ok($$update public.matches set played_on = '2001-11-01' where id = 'c1350000-0000-0000-0000-000000000002'$$,
  '23505', null, 'mover un partido a una temporada con esa jornada falla');
select throws_ok($$update public.seasons set starts_on = '2002-10-15' where label = '2002/03'$$,
  'P0001', 'Con esas fechas la temporada 2001/02 tendría dos partidos de la jornada 1.', 'mover fechas que junta jornadas falla');
select lives_ok($$update public.seasons set starts_on = '2002-09-01' where label = '2002/03'$$, 'mover fechas sin conflicto');

select set_config('request.jwt.claims', '{"sub":"a1350000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.admin_upsert_season((select id from public.seasons where label = '2002/03'), '2002/03', '2002-10-15', '2003-06-30')$$,
  'P0001', 'Con esas fechas la temporada 2001/02 tendría dos partidos de la jornada 1.', 'admin_upsert_season deja pasar el mensaje');

select ok(has_function_privilege('service_role', 'public.season_windows()', 'execute')
      and not has_function_privilege('authenticated', 'public.season_windows()', 'execute'), 'season_windows: service_role, no authenticated');
set local role service_role;
select lives_ok($$select pg_temp.m(4, 2, '2002-12-01')$$, 'service_role inserta con la validación');
select throws_ok($$select pg_temp.m(5, 2, '2002-12-08')$$, '23505', null, 'service_role tampoco duplica');
reset role;

select * from finish();
rollback;
