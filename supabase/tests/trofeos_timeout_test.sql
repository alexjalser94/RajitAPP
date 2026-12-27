begin;
create extension if not exists pgtap with schema extensions;
select plan(1);

-- 0172: sin este ajuste la API corta my_trophies a los 8 s.
select ok(
  (select proconfig @> array['statement_timeout=30s'] from pg_proc where oid = 'public.my_trophies(integer)'::regprocedure),
  'my_trophies conserva statement_timeout = 30s');

select * from finish();
rollback;
