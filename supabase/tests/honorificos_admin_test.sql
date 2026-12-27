begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

-- 0173: solo el admin lee el catálogo de honoríficos; public.trophies sigue cerrada.
insert into auth.users (id, email)
select ('a1730000-0000-0000-0000-00000000000' || n)::uuid, 'h173' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b1730000-0000-0000-0000-00000000000' || n)::uuid, ('a1730000-0000-0000-0000-00000000000' || n)::uuid,
       'h173' || n, 'H173' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 2) n;
select set_config('test.honorificos', (select string_agg(key, ',' order by key) from public.trophies where honorary), true);

select ok(not has_function_privilege('anon', 'public.honorary_catalog()', 'execute'), 'anon no ejecuta honorary_catalog');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1730000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select ok(exists (select 1 from public.honorary_catalog() where key = 'francesco' and label = 'Francesco' and emoji = '😤'),
  'el admin ve Francesco');
select is((select string_agg(key, ',' order by key) from public.honorary_catalog()), current_setting('test.honorificos'),
  'devuelve todos los honoríficos y ninguno más');
select throws_ok($$select key from public.trophies$$, '42501', null, 'ni el admin lee public.trophies directamente');

select set_config('request.jwt.claims', '{"sub":"a1730000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$select * from public.honorary_catalog()$$, '42501', 'sin permiso', 'un jugador no admin es rechazado');
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$select * from public.honorary_catalog()$$, '42501', 'sin permiso', 'una sesión sin jugador es rechazada');

select * from finish();
rollback;
