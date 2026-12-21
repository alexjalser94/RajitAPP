-- 0072: el cierre automático del partido ya no exige informes.
-- close_match_if_complete (misma firma, interna, sin grant): finished = true cuando el partido está
-- publicado, sin terminar, tiene alineación y todos los de attendance tienen recibo. Los informes
-- pendientes se pueden rellenar después (set_match_report admite partidos terminados).
-- Cerrar NO abre resultados: results_visible sigue mandando.

create or replace function public.close_match_if_complete(p_match uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.matches m set finished = true
   where m.id = p_match and m.published and not m.finished
     and exists (select 1 from public.attendance a where a.match_id = p_match)
     and not exists (select 1 from public.attendance a
                      where a.match_id = p_match
                        and not exists (select 1 from public.ballots b
                                         where b.match_id = p_match and b.voter_id = a.player_id));
end $$;
revoke execute on function public.close_match_if_complete(uuid) from public, anon, authenticated;

-- Cierra una vez los partidos que ya cumplen.
select public.close_match_if_complete(id) from public.matches where published and not finished;
