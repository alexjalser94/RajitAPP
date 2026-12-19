begin;
create extension if not exists pgtap schema extensions;
select plan(14);

insert into auth.users (id, email) values
  ('a1000000-0000-0000-0000-000000000001', 'spos1@rajitapp.vercel.app'),
  ('a1000000-0000-0000-0000-000000000002', 'spos2@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed) values
  ('b1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000001', 'spos1', 'S1', '{MC,DEL}',
   'a1000000-0000-0000-0000-000000000001/a.png', true),
  ('b1000000-0000-0000-0000-000000000002', 'a1000000-0000-0000-0000-000000000002', 'spos2', 'S2', '{}', null, false);

select ok(not has_function_privilege('anon', 'public.update_profile(text, public.player_position[], text)', 'execute'), 'anon no ejecuta update_profile');
select ok(not has_function_privilege('anon', 'public.complete_profile(text, public.player_position[], text)', 'execute'), 'anon no ejecuta complete_profile');
select ok(has_function_privilege('authenticated', 'public.update_profile(text, public.player_position[], text)', 'execute'), 'authenticated ejecuta update_profile');
select ok(has_function_privilege('authenticated', 'public.complete_profile(text, public.player_position[], text)', 'execute'), 'authenticated ejecuta complete_profile');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.update_profile('S1', '{}', 'a1000000-0000-0000-0000-000000000001/a.png')$$,
  'P0001', 'Elige entre 1 y 3 posiciones; la primera es tu favorita.', 'update_profile rechaza 0');
select throws_ok($$select public.update_profile('S1', '{MC,DEL,POR,DFC}', 'a1000000-0000-0000-0000-000000000001/a.png')$$,
  'P0001', 'Elige entre 1 y 3 posiciones; la primera es tu favorita.', 'update_profile rechaza 4');
select throws_ok($$select public.update_profile('S1', '{XX}', 'a1000000-0000-0000-0000-000000000001/a.png')$$,
  '22P02', null, 'update_profile rechaza valor invalido');
select lives_ok($$select public.update_profile('S1', '{DEL,POR}', 'a1000000-0000-0000-0000-000000000001/a.png')$$, 'update_profile acepta favorita + secundaria');
select is((select positions::text from public.players where id = 'b1000000-0000-0000-0000-000000000001'), '{DEL,POR}', 'guarda favorita primero');

select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.complete_profile('spos2', '{}', 'a1000000-0000-0000-0000-000000000002/a.png')$$,
  'P0001', 'Elige entre 1 y 3 posiciones; la primera es tu favorita.', 'complete_profile rechaza 0');
select throws_ok($$select public.complete_profile('spos2', '{POR,POR}', 'a1000000-0000-0000-0000-000000000002/a.png')$$,
  'P0001', 'Elige entre 1 y 3 posiciones; la primera es tu favorita.', 'complete_profile rechaza repetidas');
select throws_ok($$select public.complete_profile('spos2', '{XX}', 'a1000000-0000-0000-0000-000000000002/a.png')$$,
  '22P02', null, 'complete_profile rechaza valor invalido');
select lives_ok($$select public.complete_profile('spos2', '{POR}', 'a1000000-0000-0000-0000-000000000002/a.png')$$, 'complete_profile acepta 1');
select is((select positions::text from public.players where id = 'b1000000-0000-0000-0000-000000000002'), '{POR}', 'guarda la favorita');

select * from finish();
rollback;
