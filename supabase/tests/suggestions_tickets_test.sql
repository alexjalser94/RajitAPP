begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

-- 0058: sugerencias como tickets permanentes. p1 admin, p2 y p3 jugadores.
insert into auth.users (id, email)
select ('a5800000-0000-0000-0000-00000000000' || n)::uuid, 'st' || n || '@rajitapp.vercel.app' from generate_series(1, 3) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin)
select ('b5800000-0000-0000-0000-00000000000' || n)::uuid, ('a5800000-0000-0000-0000-00000000000' || n)::uuid,
       'st' || n, 'ST' || n, '{MC}'::public.player_position[], 'x/a.png', true, n = 1
  from generate_series(1, 3) n;

select set_config('request.jwt.claims', '{"sub":"a5800000-0000-0000-0000-000000000002","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.submit_suggestion('Idea uno')$$, 'el jugador envía una sugerencia');
select lives_ok($$select public.submit_suggestion('Idea dos')$$, 'y otra');
select throws_ok($$delete from public.suggestions$$, '42501', null, 'authenticated no puede borrar tickets');
reset role;

select is((select author_name from public.suggestions where body = 'Idea uno'), 'ST2', 'guarda author_name');
select is((select ticket_no from public.suggestions where body = 'Idea dos')
        - (select ticket_no from public.suggestions where body = 'Idea uno'), 1::bigint, 'ticket_no secuencial');

delete from public.players where id = 'b5800000-0000-0000-0000-000000000002';
select is((select count(*)::int from public.suggestions where body in ('Idea uno', 'Idea dos')
            and player_id is null and author_name = 'ST2'), 2, 'borrar al jugador conserva sus tickets');

select set_config('request.jwt.claims', '{"sub":"a5800000-0000-0000-0000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from public.suggestions where body in ('Idea uno', 'Idea dos')), 2, 'el admin lee los tickets');
reset role;

select set_config('request.jwt.claims', '{"sub":"a5800000-0000-0000-0000-000000000003","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from public.suggestions where body in ('Idea uno', 'Idea dos')), 0, 'un miembro no ve los ajenos');
reset role;

select ok(not has_table_privilege('authenticated', 'public.suggestions', 'delete')
          and not has_table_privilege('authenticated', 'public.suggestions', 'update'), 'sin DELETE/UPDATE directo');

select * from finish();
rollback;
