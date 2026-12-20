begin;
create extension if not exists pgtap with schema extensions;
select plan(4);

insert into auth.users (id, email) values ('a8000000-0000-0000-0000-000000000001', 'hard1@rajitapp.vercel.app');
insert into public.players (id, user_id, username, display_name, full_name, positions, avatar_path, profile_completed)
values ('b8000000-0000-0000-0000-000000000001', 'a8000000-0000-0000-0000-000000000001', 'hard1', '@hard1', 'Nombre Real', '{MC}', 'a8000000-0000-0000-0000-000000000001/a.png', true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a8000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$select id, display_name, username, positions, avatar_path, is_admin, pending from public.players$$, 'un miembro lee las columnas públicas');
select throws_ok($$select full_name from public.players$$, '42501', null, 'un miembro no lee el nombre real');
select throws_ok($$select * from public.players$$, '42501', null, 'select * tampoco');
reset role;

select is((select allowed_mime_types from storage.buckets where id = 'avatars'), array['image/jpeg', 'image/png', 'image/webp'], 'avatares sin SVG');

select * from finish();
rollback;
