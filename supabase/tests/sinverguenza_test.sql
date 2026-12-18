begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

-- Fixtures (año 2045, aislado). M1..M10 terminados en 2045, M11 sin terminar en 2045, M12 terminado en 2044.
insert into auth.users (id, email)
select ('a4500000-0000-0000-0000-00000000000' || n)::uuid, 's45' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b4500000-0000-0000-0000-00000000000' || n)::uuid, ('a4500000-0000-0000-0000-00000000000' || n)::uuid,
       's45' || n, 'S45' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 3) n;
insert into public.matches (id, played_on, opponent, published, finished, goals_for, goals_against, voting_closes_at, created_by)
select ('c4500000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid,
       make_date(case when n = 12 then 2044 else 2045 end, 1, n), 'R' || n, true, n <> 11, 1, 0,
       now() - interval '1 day', 'b4500000-0000-0000-0000-000000000001'
  from generate_series(1, 12) n;
-- p2: 10 faltas en M1..M10 con motivos mezclados. p3: 9 en M1..M9 + M11 (sin terminar) + M12 (2044).
insert into public.match_signups (match_id, player_id, status, absence_reason)
select ('c4500000-0000-0000-0000-0000000000' || lpad(to_hex(n), 2, '0'))::uuid, ('b4500000-0000-0000-0000-00000000000' || p)::uuid,
       'absent', (array['viaje', 'lesion', 'familia', 'trabajo', 'otro', null, 'viaje', 'lesion', null, 'familia'])[least(n, 10)]
  from generate_series(1, 12) n, generate_series(2, 3) p
 where (p = 2 and n <= 10) or (p = 3 and n not in (10));

create temp table ts as
select p.n, t.key, t.ok from generate_series(2, 3) p(n),
  lateral public.trophy_status(('b4500000-0000-0000-0000-00000000000' || p.n)::uuid, 2045) t;
select ok((select ok from ts where n = 2 and key = 'sinverguenza'), 'sinverguenza: 10 faltas con motivos mezclados');
select ok((select ok from ts where n = 3 and key = 'sinverguenza') is false,
  'sinverguenza: 9 no bastan (no terminado y año anterior no cuentan)');
select ok(not has_function_privilege('authenticated', 'public.trophy_status(uuid, int)', 'execute'), 'trophy_status sigue siendo interna');
-- Con una falta más por lesión en un partido terminado del año, p3 llega a 10.
update public.matches set finished = true where id = 'c4500000-0000-0000-0000-00000000000b';
select ok((select ok from public.trophy_status('b4500000-0000-0000-0000-000000000003', 2045) where key = 'sinverguenza'),
  'sinverguenza: al terminar el partido la falta cuenta');
-- La lesión sigue sumando a El pupas: p2 tiene 2, añadimos 3 más cambiando motivos.
update public.match_signups set absence_reason = 'lesion'
 where player_id = 'b4500000-0000-0000-0000-000000000002' and match_id in
   ('c4500000-0000-0000-0000-000000000001', 'c4500000-0000-0000-0000-000000000003', 'c4500000-0000-0000-0000-000000000004');
select ok((select ok from public.trophy_status('b4500000-0000-0000-0000-000000000002', 2045) where key = 'el_pupas'), 'lesión suma a El pupas');
select ok((select ok from public.trophy_status('b4500000-0000-0000-0000-000000000002', 2045) where key = 'sinverguenza'), 'y también a El Sinvergüenza');

select * from finish();
rollback;
