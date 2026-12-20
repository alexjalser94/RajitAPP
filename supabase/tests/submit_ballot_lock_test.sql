begin;
create extension if not exists pgtap with schema extensions;
select plan(3);

-- 0056: el partido se bloquea FOR UPDATE antes del primer insert (evita deadlock 40P01).
create temp table def as select lower(pg_get_functiondef('public.submit_ballot(uuid, jsonb, jsonb, numeric, numeric, text)'::regprocedure)) d;
select ok((select position('from public.matches where id = p_match for update' in d) > 0 from def), 'toma for update sobre matches');
select ok((select position('from public.matches where id = p_match for update' in d) < position('insert into' in d) from def),
          'for update antes del primer insert');
select is((select (length(d) - length(replace(d, 'for update', ''))) / length('for update') from def), 1, 'un solo bloqueo (sin el tardío)');

select * from finish();
rollback;
