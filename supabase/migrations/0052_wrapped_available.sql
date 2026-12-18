-- Ids de los partidos con resumen (match_wrapped) disponible: publicados, terminados y con
-- resultados visibles (votación cerrada y >= umbral de recibos). Solo ids, sin conteos.
create function public.matches_with_summary() returns setof uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query select m.id from public.matches m where m.published and m.finished and public.results_visible(m.id);
end $$;

revoke all on function public.matches_with_summary() from public, anon, authenticated;
grant execute on function public.matches_with_summary() to authenticated;
