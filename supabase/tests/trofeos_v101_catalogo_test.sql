begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

-- Catálogo.
select cmp_ok((select count(*)::int from public.trophies), '>=', 339, 'catálogo de trofeos');
select is((select count(distinct sort)::int from public.trophies where sort between 71 and 156), 86, 'sorts 71-156 únicos');
select is((select count(*)::int from public.trophies where secret), 288, '288 trofeos secretos (12 + 42 + 51 + 37 + 26 + 23 + 4 + 19 + 14 + 17 + 4 + 39)');
select is((select count(*)::int from public.trophies where negative), 126, '126 trofeos negativos (29 + 32 + 14 + 15 + 13 + 9 + 3 + 11)');
select ok(not (select negative from public.trophies where key = 'el_antiheroe'), 'el antihéroe no es negativo');
select is((select count(*) from public.trophies where coalesce(descripcion, '') = '' and not honorary), 0::bigint,
          'descripciones no vacías');
select is((select label from public.trophies where key = 'punteria_feria'), 'Stormtrooper', 'punteria_feria es Stormtrooper');
select ok((select bool_and(season) from public.trophies
            where key in ('florentino_perez', 'la_gran_estafa', 'matrimonio_perfecto')), 'trofeos de fin de temporada');

-- trophy_status_v2 interna.
select ok(not has_function_privilege('authenticated', 'public.trophy_status_v2(uuid)', 'execute'), 'authenticated no ejecuta v2');
select ok(not has_function_privilege('anon', 'public.trophy_status_v2(uuid)', 'execute'), 'anon no ejecuta v2');
select ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p
            where p.oid = 'public.trophy_status_v2(uuid)'::regprocedure), 'v2 security definer y search_path vacío');

-- Fixtures: p1 con 10 negativos no revocables; p2 con todos los no honoríficos.
insert into auth.users (id, email)
select ('a8600000-0000-0000-0000-00000000000' || n)::uuid, 'v101' || n || '@rajitapp.vercel.app' from generate_series(1, 2) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('b8600000-0000-0000-0000-00000000000' || n)::uuid, ('a8600000-0000-0000-0000-00000000000' || n)::uuid,
       'v101_' || n, 'V' || n, '{MC}'::public.player_position[], 'x/a.png', true from generate_series(1, 2) n;
insert into public.player_trophies (player_id, trophy_key)
select 'b8600000-0000-0000-0000-000000000001', k
  from unnest(array['persona_non_grata', 'guatemala_guatepeor', 'expediente_x', 'el_encantador_de_serpientes',
                    'el_espantapajaros', 'pinocho', 'el_calvario', 'sospechoso_habitual',
                    'coleccionista_desgracias', 'numero_bestia']) k;
-- Revocables fuera solo en esta transacción para que my_trophies no los retire.
update public.trophies set revocable = false;
insert into public.player_trophies (player_id, trophy_key)
select 'b8600000-0000-0000-0000-000000000002', t.key from public.trophies t
 where not t.honorary and t.key not in ('cristobal_colon', 'caza_tesoros', 'el_antiheroe');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8600000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'el_antiheroe'), null, 'antihéroe con 10 negativos');
select is((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null, 'sin Colón con pocos trofeos');
select is((select row(label, emoji, descripcion, unlocked_at)::text from public.my_trophies(2001) where key = 'secreto_145'),
          row('Trofeo secreto', '❓', '', null::timestamptz)::text, 'secreto no conseguido enmascarado');
select is((select count(*)::int from public.my_trophies(2001) where key = 'club_27'), 0, 'la key del secreto no se filtra');
select cmp_ok((select count(*)::int from public.my_trophies(2001)), '>=', 339, 'my_trophies devuelve todo el catálogo');

select set_config('request.jwt.claims', '{"sub":"a8600000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select isnt((select unlocked_at from public.my_trophies(2001) where key = 'cristobal_colon'), null,
            'Colón con todos los no honoríficos (incluidas las metas)');
reset role;

select * from finish();
rollback;
