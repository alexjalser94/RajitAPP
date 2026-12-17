begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- Fixtures: p1 y p2 miembros, sin partidos (solo trofeos honoríficos).
insert into auth.users (id, email)
select ('a5000000-0000-0000-0000-00000000000' || n)::uuid, 't5' || n || '@rajitapp.vercel.app'
  from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b5000000-0000-0000-0000-00000000000' || n)::uuid, ('a5000000-0000-0000-0000-00000000000' || n)::uuid,
       't5' || n, 'T5' || n, '{MC}'::public.player_position[], 'x/a.png', true, false
  from generate_series(1, 2) n;

select col_default_is('public', 'player_trophies', 'seen', 'false', 'seen nace a false (el backfill usó true)');
select col_not_null('public', 'player_trophies', 'seen', 'seen not null');
select ok(not has_function_privilege('anon', 'public.unseen_trophies()', 'execute'), 'anon sin unseen_trophies');
select ok(not has_function_privilege('anon', 'public.mark_trophies_seen(text[])', 'execute'), 'anon sin mark_trophies_seen');

-- p1: un trofeo visto y uno nuevo; p2: uno nuevo.
insert into public.player_trophies (player_id, trophy_key, seen) values
  ('b5000000-0000-0000-0000-000000000001', 'notable', true),
  ('b5000000-0000-0000-0000-000000000001', 'debutante', default),
  ('b5000000-0000-0000-0000-000000000002', 'debutante', default);
insert into public.honorary_trophies (player_id, trophy_key, season, reason)
values ('b5000000-0000-0000-0000-000000000001', 'mejor_amigo', 2001, 'test');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a5000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select array_agg(key order by key) from public.unseen_trophies()), array['debutante'], 'solo mis trofeos sin ver');
do $$ begin perform public.my_trophies(2001); end $$;
select is((select array_agg(key order by key) from public.unseen_trophies()), array['debutante', 'mejor_amigo'], 'trofeo nuevo de my_trophies sale sin ver');
do $$ begin perform public.mark_trophies_seen(array['debutante', 'mejor_amigo']); end $$;
select is((select count(*)::int from public.unseen_trophies()), 0, 'marcados como vistos');

select set_config('request.jwt.claims', '{"sub":"a5000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
do $$ begin perform public.mark_trophies_seen(array['notable']); end $$;
select is((select array_agg(key) from public.unseen_trophies()), array['debutante'], 'p2 solo ve lo suyo');
reset role;
select is((select seen from public.player_trophies where player_id = 'b5000000-0000-0000-0000-000000000002' and trophy_key = 'debutante'),
          false, 'p1 no marcó los de p2');

-- Revocable perdido y recuperado: vuelve a avisar.
delete from public.honorary_trophies where player_id = 'b5000000-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a5000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
do $$ begin perform public.my_trophies(2001); end $$;
reset role;
select ok(not exists (select 1 from public.player_trophies where player_id = 'b5000000-0000-0000-0000-000000000001'
                       and trophy_key = 'mejor_amigo'), 'revocable perdido se borra');
insert into public.honorary_trophies (player_id, trophy_key, season, reason)
values ('b5000000-0000-0000-0000-000000000001', 'mejor_amigo', 2001, 'test');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a5000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
do $$ begin perform public.my_trophies(2001); end $$;
select is((select array_agg(key) from public.unseen_trophies()), array['mejor_amigo'], 'recuperado vuelve sin ver');
-- unlocked_at estable entre llamadas (no se borra y reinserta si sigue concedido).
reset role;
create temp table t5_ts as select unlocked_at from public.player_trophies
 where player_id = 'b5000000-0000-0000-0000-000000000001' and trophy_key = 'mejor_amigo';
set local role authenticated;
do $$ begin perform public.my_trophies(2001); end $$;
reset role;
select is((select unlocked_at from public.player_trophies where player_id = 'b5000000-0000-0000-0000-000000000001'
            and trophy_key = 'mejor_amigo'), (select unlocked_at from t5_ts), 'unlocked_at estable');

select * from finish();
rollback;
