-- Simulación de XP, rarezas y ADN (solo lectura). Necesita 0154-0168 aplicadas: ejecutarla en local sobre una COPIA de
-- producción antes del push, o en producción después. Superusuario: psql -v u=5 -At -f supabase/ops/xp_sim.sql
-- Revisar si alguien pasa de prestigio 1 en la carga inicial, si un ADN acapara más de la mitad de la plantilla o si un
-- épico/legendario lo tienen u o más jugadores: se corrige rareza o umbral, nunca el saldo.
\if :{?u}
\else
  \set u 5
\endif
set search_path = public;
begin read only;
\echo XP por jugador (nivel)
select string_agg(t.total||'/L'||l.level||'P'||l.prestige, ' ' order by t.total desc) from public.xp_totals(null) t join players p on p.id=t.player_id and p.active, lateral public.xp_level(t.total) l;
\echo XP por familia
select string_agg(family||'='||s, ' ' order by s desc) from (select family,sum(amount) s from xp_entries where voided_at is null group by 1) z;
\echo rareza|total|con titular|media titulares|max
select t.rarity, count(*) tot, count(*) filter (where c>0) con, round(avg(c) filter (where c>0),1) media_tit, max(c) from trophies t left join (select trophy_key,count(*) c from player_trophies group by 1) z on z.trophy_key=t.key group by 1 order by 2;
\echo epicos/legendarios frecuentes
select t.rarity,t.key,count(*) from player_trophies pt join trophies t on t.key=pt.trophy_key join players p on p.id=pt.player_id and p.active where t.rarity in ('epic','legendary') group by 1,2 having count(*)>=:u order by 1,3 desc;
\echo comunes sin nadie
select string_agg(key,' ') from trophies t where rarity='common' and not exists (select 1 from player_trophies where trophy_key=t.key);
\echo grados
select string_agg(grade||':'||c,' ' order by grade) from (select grade,count(*) c from trophy_owned() group by 1) z;
\echo ADN
select primary_id,state,count(*) from adn_states where publication_id=(select id from adn_publications order by published_at desc, seq desc limit 1) group by 1,2 order by 3 desc;
rollback;
