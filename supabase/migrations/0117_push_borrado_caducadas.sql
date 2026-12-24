-- 0117: en producción service_role solo tiene Dxtm en estas tablas (en local, todo por privilegios por
-- defecto) y el código usa la service key directamente. Mínimo necesario:
--   lib/sync-calendar.ts: select *, insert y update en matches; select id where is_admin en players.
--   lib/push.ts (sendTest): delete de la suscripción caducada (410), filtrando por endpoint y player_id.
grant select, insert, update on public.matches to service_role;
grant select (id, is_admin) on public.players to service_role;
grant select (player_id, endpoint), delete on public.push_subscriptions to service_role;
