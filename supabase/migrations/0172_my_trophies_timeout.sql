-- 0172 (v1.1.0): my_trophies también refresca récords cuando toca y la API la cortaba a los 8 s.
-- PostgREST aplica el statement_timeout de la función a su transacción. Un create or replace lo pierde: repetirlo.
alter function public.my_trophies(integer) set statement_timeout = '30s';
