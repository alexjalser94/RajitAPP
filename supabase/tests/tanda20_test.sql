begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- 0078: Wrapped de temporada y clasificación abarcan toda la temporada (cruza de año).
-- p1..p5 juegan M1 (1998-12-20) y M2 (1999-01-10), ambos cerrados; M3 (1999-01-17) sigue abierto.
-- Votan p1, p2, p3 en los tres partidos (p4: 7 de cada uno).
insert into auth.users (id, email)
select ('a7800000-0000-0000-0000-00000000000' || n)::uuid, 'tv' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b7800000-0000-0000-0000-00000000000' || n)::uuid, ('a7800000-0000-0000-0000-00000000000' || n)::uuid,
       'tv' || n, 'TV' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 5) n;
insert into public.matches (id, played_on, kickoff, opponent, published, voting_closes_at, created_by) values
  ('c7800000-0000-0000-0000-000000000001', '1998-12-20', '00:00', 'Diciembre', true, now() + interval '1 day', 'b7800000-0000-0000-0000-000000000001'),
  ('c7800000-0000-0000-0000-000000000002', '1999-01-10', '00:00', 'Enero', true, now() + interval '1 day', 'b7800000-0000-0000-0000-000000000001'),
  ('c7800000-0000-0000-0000-000000000003', '1999-01-17', '00:00', 'Abierto', true, now() + interval '1 day', 'b7800000-0000-0000-0000-000000000001');
insert into public.attendance (match_id, player_id, role)
select m, ('b7800000-0000-0000-0000-00000000000' || n)::uuid, 'played'
  from generate_series(1, 5) n, unnest(array['c7800000-0000-0000-0000-000000000001', 'c7800000-0000-0000-0000-000000000002',
                                             'c7800000-0000-0000-0000-000000000003']::uuid[]) m;

create temp table papeletas (n int primary key, r jsonb, a jsonb);
insert into papeletas
select v, (select jsonb_agg(jsonb_build_object('target_id', 'b7800000-0000-0000-0000-00000000000' || t, 'kind', 'player', 'score', 7))
             from generate_series(1, 5) t where t <> v),
       jsonb_build_object('mvp', 'b7800000-0000-0000-0000-000000000004', 'dandy', 'b7800000-0000-0000-0000-000000000005',
                          'vaya_dia', 'b7800000-0000-0000-0000-00000000000' || case when v = 1 then 2 else 1 end)
  from generate_series(1, 3) v;
grant select on papeletas to authenticated;

set local role authenticated;
do $$
declare v int; m uuid;
begin
  for v in 1..3 loop
    perform set_config('request.jwt.claims', '{"sub":"a7800000-0000-0000-0000-00000000000' || v || '","role":"authenticated"}', true);
    foreach m in array array['c7800000-0000-0000-0000-000000000001', 'c7800000-0000-0000-0000-000000000002',
                             'c7800000-0000-0000-0000-000000000003']::uuid[] loop
      perform public.submit_ballot(m, (select r from papeletas where n = v), (select a from papeletas where n = v));
    end loop;
  end loop;
end $$;
reset role;
-- Cierra la votación de M1 y M2.
update public.matches set voting_closes_at = now() - interval '1 minute', finished = true
 where id in ('c7800000-0000-0000-0000-000000000001', 'c7800000-0000-0000-0000-000000000002');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7800000-0000-0000-0000-000000000004","role":"authenticated"}', true);
-- Clasificación: el año se ignora; cuenta M1 + M2 (cerrados), no M3 (abierto).
select is((select rated::int from public.season_rankings(1998) where player_id = 'b7800000-0000-0000-0000-000000000004'), 2, 'ranking 1998 = temporada (2 partidos cerrados)');
select is((select rated::int from public.season_rankings(1999) where player_id = 'b7800000-0000-0000-0000-000000000004'), 2, 'ranking 1999 = misma temporada');
select is((select mvp::int from public.season_rankings(1999) where player_id = 'b7800000-0000-0000-0000-000000000004'), 2, 'MVP de ambos años');
select is((select played::int from public.season_rankings(1998) where player_id = 'b7800000-0000-0000-0000-000000000004'), 3, 'jugados: los 3 publicados');
select is((select count(*)::int from public.season_rankings(1998) where player_id::text like 'b7800000%'), 5, 'sin duplicados');
-- p4 no votó M3: el ranking en vivo tampoco lo incluye.
select is((select rated::int from public.season_rankings_live(1998) where player_id = 'b7800000-0000-0000-0000-000000000004'), 2, 'en vivo sin recibo propio: sin M3');
-- Wrapped de temporada.
select is((public.season_wrapped(1998)->>'rated')::int, 2, 'wrapped 1998 abarca los dos años');
select is(public.season_wrapped(1999)->'rated', public.season_wrapped(1998)->'rated', 'un solo Wrapped para 1998 y 1999');
-- (la semilla local trae partidos de otros años: solo se comprueba el formato y el primer año)
select matches(public.season_wrapped(1999)->>'season', '^1998/[0-9]{2}$', 'etiqueta de temporada');
select is((public.season_wrapped(1999)->'awards'->>'mvp')::int, 2, 'premios de toda la temporada');
-- Umbral: p1 solo tiene 2 notas por partido (no se vota a sí mismo) -> sin media.
select is((select rated::int from public.season_rankings(1998) where player_id = 'b7800000-0000-0000-0000-000000000001'), 0, 'por debajo de k: sin partidos puntuados');
-- p1 votó M3 (abierto, 3 recibos): su ranking en vivo sí lo incluye.
select set_config('request.jwt.claims', '{"sub":"a7800000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select rated::int from public.season_rankings_live(1999) where player_id = 'b7800000-0000-0000-0000-000000000004'), 3, 'en vivo con recibo propio: M1 + M2 + M3');
reset role;

select * from finish();
rollback;
