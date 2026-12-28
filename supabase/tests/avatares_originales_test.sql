begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, email)
select ('a9740000-0000-0000-0000-00000000000' || i)::uuid, 'av' || i || '@rajitapp.vercel.app' from generate_series(1, 4) i;
-- 1: con recorte; 2: sin recortar (avatar_path = original); 3: inactivo; el usuario 4 no es miembro.
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, active)
select ('b9740000-0000-0000-0000-00000000000' || i)::uuid, ('a9740000-0000-0000-0000-00000000000' || i)::uuid,
       'av' || i, '@av' || i, '{MC}', 'a9740000-0000-0000-0000-00000000000' || i || '/' || f, true, i <> 3
  from (values (1, 'cutout.webp'), (2, 'avatar.jpg'), (3, 'cutout.webp')) v(i, f);
insert into storage.objects (bucket_id, name)
select 'avatars', 'a9740000-0000-0000-0000-00000000000' || f
  from unnest(array['1/avatar.jpg', '1/cutout.webp', '2/avatar.jpg', '3/avatar.jpg', '3/cutout.webp']) f;
insert into public.month_award_results (month, awards, last_match)
values ('1990-01-01', '[{"key":"paquete","holders":[{"player_id":"b9740000-0000-0000-0000-000000000001","avatar_path":"a9740000-0000-0000-0000-000000000001/avatar.jpg"}]}]', null);

create function pg_temp.visibles() returns text[] language sql as $$
  select coalesce(array_agg(right(name, length(name) - 35) order by name), '{}') from storage.objects
   where bucket_id = 'avatars' and name like 'a9740000-%'
$$;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a9740000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(pg_temp.visibles(), array['1/avatar.jpg', '1/cutout.webp', '2/avatar.jpg', '3/cutout.webp'],
          'el dueño lee su original y la actual; de los demás, solo la actual (también inactivos)');
select is((select awards->0->'holders'->0->>'avatar_path' from public.month_winners() where month = '1990-01-01'),
          'a9740000-0000-0000-0000-000000000001/cutout.webp', 'premios congelados: la foto actual, no la del cierre');
select set_config('request.jwt.claims', '{"sub":"a9740000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(pg_temp.visibles(), array['1/cutout.webp', '2/avatar.jpg', '3/cutout.webp'], 'otro miembro no lee la original ajena');
select set_config('request.jwt.claims', '{"sub":"a9740000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(pg_temp.visibles(), array['3/avatar.jpg', '3/cutout.webp'], 'un inactivo solo lee su carpeta');
select set_config('request.jwt.claims', '{"sub":"a9740000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(pg_temp.visibles(), '{}'::text[], 'no miembro: nada');
reset role;
set local role anon;
select is(pg_temp.visibles(), '{}'::text[], 'anon: nada');
reset role;

select * from finish();
rollback;
