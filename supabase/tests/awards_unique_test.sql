begin;
create extension if not exists pgtap with schema extensions;
select plan(7);
select set_config('request.jwt.claims', '{"sub":"ae540000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- 0054: como máximo un MVP, un Dandy y un ÑVP por partido. Medias en M1/M2: p1 9, p2 8, p3 6, p4 5.
insert into auth.users (id, email)
select ('ae540000-0000-0000-0000-00000000000' || n)::uuid, 'au' || n || '@rajitapp.vercel.app' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('be540000-0000-0000-0000-00000000000' || n)::uuid, ('ae540000-0000-0000-0000-00000000000' || n)::uuid,
       'au' || n, 'AU' || n, '{MC}', 'x/a.png', true from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by)
select ('ce540000-0000-0000-0000-00000000000' || n)::uuid, current_date, 'U' || n, true,
       now() - interval '1 day', 'be540000-0000-0000-0000-000000000001' from generate_series(1, 2) n;
insert into public.ballots (match_id, voter_id)
select ('ce540000-0000-0000-0000-00000000000' || m)::uuid, ('be540000-0000-0000-0000-00000000000' || p)::uuid
  from generate_series(1, 2) m, generate_series(1, 3) p;
insert into public.ratings (match_id, target_id, kind, score)
select ('ce540000-0000-0000-0000-00000000000' || m)::uuid, ('be540000-0000-0000-0000-00000000000' || p)::uuid,
       'player', (array[9, 8, 6, 5])[p]
  from generate_series(1, 2) m, generate_series(1, 4) p, generate_series(1, 3) n;
-- M1: MVP p1/p2 2-2; Dandy p2/p3 1-1; ÑVP p3/p4 2-2. M2: solo MVP p3/p4 1-1.
insert into public.award_votes (match_id, award, target_id)
select ('ce540000-0000-0000-0000-00000000000' || m)::uuid, a::public.award, ('be540000-0000-0000-0000-00000000000' || p)::uuid
  from (values (1,'mvp',1),(1,'mvp',1),(1,'mvp',2),(1,'mvp',2),
               (1,'dandy',2),(1,'dandy',3),
               (1,'vaya_dia',3),(1,'vaya_dia',3),(1,'vaya_dia',4),(1,'vaya_dia',4),
               (2,'mvp',3),(2,'mvp',4)) v(m, a, p);

select is((select target_id from public.match_award_winners('ce540000-0000-0000-0000-000000000001'::uuid) where award = 'mvp'),
  'be540000-0000-0000-0000-000000000001'::uuid, 'empate MVP: gana la mayor media');
select is((select target_id from public.match_award_winners('ce540000-0000-0000-0000-000000000001'::uuid) where award = 'dandy'),
  'be540000-0000-0000-0000-000000000002'::uuid, 'empate Dandy: gana la mayor media');
select is((select target_id from public.match_award_winners('ce540000-0000-0000-0000-000000000001'::uuid) where award = 'vaya_dia'),
  'be540000-0000-0000-0000-000000000004'::uuid, 'empate ÑVP: gana la menor media');
select is((select max(c) from (select count(*) c from public.match_award_winners() w
            where w.match_id::text like 'ce54%' group by w.match_id, w.award) q),
  1::bigint, 'nunca más de un ganador por partido y premio');
select is((select count(*) from public.match_award_winners('ce540000-0000-0000-0000-000000000002'::uuid) where award <> 'mvp'),
  0::bigint, 'sin votos de Dandy/ÑVP no hay ganador');
select is((select count(*) filter (where mvp) + count(*) filter (where dandy) + count(*) filter (where vaya_dia)
             from public.stat_rows() where match_id::text like 'ce54%'),
  4::bigint, 'stat_rows: 3 premios en M1 y solo MVP en M2');
select is((select target_id from public.stat_rows() where match_id = 'ce540000-0000-0000-0000-000000000002' and mvp),
  'be540000-0000-0000-0000-000000000003'::uuid, 'stat_rows usa la misma regla (M2: mayor media)');

select * from finish();
rollback;
