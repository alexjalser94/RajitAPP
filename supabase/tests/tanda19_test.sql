begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- 0076: la temporada acaba con la última jornada (no con el año). Temporada 1998-1999:
-- m1 (1998) y m2 (1999) terminados; m3 (1999) pendiente. p1 juega m1 y m2; p2 solo m1; p3 espectador en m1 y m2.
delete from public.matches;  -- aísla el caso (rollback al final)
insert into auth.users (id, email)
select ('a7600000-0000-0000-0000-00000000000' || n)::uuid, 'tj' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at)
select ('b7600000-0000-0000-0000-00000000000' || n)::uuid, ('a7600000-0000-0000-0000-00000000000' || n)::uuid,
       'tj' || n, 'TJ' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1, '1990-01-01'
  from generate_series(1, 3) n;
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by) values
  ('c7600000-0000-0000-0000-000000000001', '1998-12-01', '00:00', 'A', true, true, 1, 0, now() - interval '1 day', 'b7600000-0000-0000-0000-000000000001'),
  ('c7600000-0000-0000-0000-000000000002', '1999-01-10', '00:00', 'B', true, true, 1, 0, now() - interval '1 day', 'b7600000-0000-0000-0000-000000000001'),
  ('c7600000-0000-0000-0000-000000000003', '1999-01-20', '00:00', 'C', true, false, 0, 0, now() + interval '1 day', 'b7600000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role) values
  ('c7600000-0000-0000-0000-000000000001', 'b7600000-0000-0000-0000-000000000001', 'played'),
  ('c7600000-0000-0000-0000-000000000001', 'b7600000-0000-0000-0000-000000000002', 'played'),
  ('c7600000-0000-0000-0000-000000000002', 'b7600000-0000-0000-0000-000000000001', 'played');
insert into public.match_signups (match_id, player_id, status, signup_role) values
  ('c7600000-0000-0000-0000-000000000001', 'b7600000-0000-0000-0000-000000000003', 'attended', 'spectator'),
  ('c7600000-0000-0000-0000-000000000002', 'b7600000-0000-0000-0000-000000000003', 'attended', 'spectator');

create function pg_temp.t(p int, y int, k text) returns boolean language sql as $$
  select ok from public.trophy_status(('b7600000-0000-0000-0000-00000000000' || p)::uuid, y) where key = k $$;

select ok(not public.season_closed(1998) and not public.season_over(), 'año 1998 acabado, temporada no: no cerrada');
select ok(not pg_temp.t(1, 1998, 'omnipresente') and not pg_temp.t(1, 1999, 'omnipresente'), 'omnipresente: espera al fin de temporada');
select ok(not pg_temp.t(3, 1999, 'la_12'), 'la 12: espera al fin de temporada');
select ok(public.report_edit_closed('c7600000-0000-0000-0000-000000000001') is false, 'informes abiertos con la temporada en curso');

update public.matches set finished = true, voting_closes_at = now() - interval '1 minute' where id = 'c7600000-0000-0000-0000-000000000003';
select ok(public.season_over() and public.season_closed(1998) and public.season_closed(1999), 'última jornada terminada: temporada cerrada');
select ok(public.report_edit_closed('c7600000-0000-0000-0000-000000000001'), '14 días desde el último partido de la temporada');
select ok(pg_temp.t(1, 1999, 'omnipresente'), 'omnipresente: más partidos de toda la temporada');
select ok(not pg_temp.t(1, 1998, 'omnipresente'), 'omnipresente: sin duplicado en el año anterior');
select ok(not pg_temp.t(2, 1999, 'omnipresente'), 'omnipresente: solo el que más jugó');
select ok(pg_temp.t(2, 1999, 'tu_quien_eres'), '¿tú quién eres?: menos partidos de la temporada (sumando 1998 y 1999)');
select ok(pg_temp.t(3, 1999, 'la_12') and not pg_temp.t(3, 1998, 'la_12'), 'la 12: toda la temporada, solo en el último año');

update public.matches set played_on = current_date - 3 where id = 'c7600000-0000-0000-0000-000000000003';
select ok(not public.report_edit_closed('c7600000-0000-0000-0000-000000000001'), 'menos de 14 días desde el último partido: abiertos');

select * from finish();
rollback;
