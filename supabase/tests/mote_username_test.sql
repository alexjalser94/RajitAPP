begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

-- 0063: el mote visible es el usuario; el nombre real va a full_name y no se edita.
insert into auth.users (id, email) values ('a7000000-0000-0000-0000-000000000001', 'bronco@rajitapp.vercel.app');
insert into public.invites (code, expires_at, reusable) values ('mote-test-code-1', now() + interval '1 day', true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.redeem_invite('mote-test-code-1', 'Alejandro Jaldo');
reset role;

select is((select display_name from public.players where username = 'bronco'), 'Bronco', 'display_name = usuario con inicial en mayuscula');
select is((select full_name from public.players where username = 'bronco'), 'Alejandro Jaldo', 'el nombre real va a full_name');

update public.players set positions = '{POR}', avatar_path = 'a7000000-0000-0000-0000-000000000001/a.png', profile_completed = true where username = 'bronco';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a7000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select public.update_profile('Otro Nombre', '{POR,DEL}', 'a7000000-0000-0000-0000-000000000001/a.png');
reset role;

select is((select display_name from public.players where username = 'bronco'), 'Bronco', 'update_profile no cambia el mote');
select is((select full_name from public.players where username = 'bronco'), 'Alejandro Jaldo', 'update_profile no cambia el nombre real');
select is((select positions::text from public.players where username = 'bronco'), '{POR,DEL}', 'update_profile guarda posiciones');

select * from finish();
rollback;
