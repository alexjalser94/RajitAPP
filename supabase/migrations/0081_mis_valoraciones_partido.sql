-- 0081: el propio jugador (o DT) ve las notas individuales que recibió en un partido.
-- Solo resultados finales (results_visible: votación cerrada y >= k recibos) y >= k
-- valoraciones de ese tipo. Objetivo siempre me(); solo notas, ordenadas de mayor a
-- menor (sin ids, orden de llegada, fecha, comentarios ni chapas). Nunca en vivo.
create function public.my_match_ratings(p_match uuid)
returns numeric[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(r.score order by r.score desc), '{}')
    from public.ratings r
   where r.match_id = p_match
     and r.target_id = public.me()
     and public.results_visible(p_match)
     and (select count(*) from public.ratings r2
           where r2.match_id = p_match and r2.target_id = r.target_id
             and r2.kind = r.kind) >= public.anon_threshold()
$$;

revoke execute on function public.my_match_ratings(uuid) from public, anon;
grant execute on function public.my_match_ratings(uuid) to authenticated;
