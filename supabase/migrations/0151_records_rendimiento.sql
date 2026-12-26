-- Rendimiento de records_cache_refresh: con estadísticas ausentes o atrasadas el planificador estima 1 fila en las CTE de
-- card_badge_balance (0112) y anida bucles sobre ratings (medido: 34 s de 35 s). Con hash/merge join no depende de la estimación.
-- Solo cambia el plan: mismo cuerpo, firma y grants. Un «create or replace» posterior de la función pierde este ajuste.
alter function public.card_badge_balance() set enable_nestloop = off;
