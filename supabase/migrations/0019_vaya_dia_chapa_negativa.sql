-- La chapa "¡VAYA DÍA!" es negativa (mala actuación); la 0015 la dio de alta como positiva.
-- Solo se cambia si ninguna valoración la usa como positiva (el trigger de ratings exige coherencia).
update public.badges b set kind = 'negative'
 where b.key = 'vaya_dia_chapa' and b.kind = 'positive'
   and not exists (select 1 from public.ratings r where r.pos_badge = b.key);
