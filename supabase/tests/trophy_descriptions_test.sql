begin;
create extension if not exists pgtap with schema extensions;
select plan(1);
select is((select count(*) from public.trophies where coalesce(descripcion, '') = '' and not honorary), 0::bigint,
          'todos los trofeos no honoríficos tienen requisito');
select * from finish();
rollback;
