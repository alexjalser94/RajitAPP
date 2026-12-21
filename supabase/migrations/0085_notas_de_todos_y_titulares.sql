-- RajitAPP 0085
-- A) Ampliación de lo visible DECIDIDA POR EL DUEÑO: cualquier miembro ve la distribución
--    anónima de notas de cada objetivo de un partido (como my_match_ratings de 0081, pero de
--    todos). Solo resultados finales (results_visible: votación cerrada), nunca en vivo, y por
--    objetivo solo con >= anon_threshold() valoraciones de ese tipo. Devuelve solo notas
--    ordenadas por valor: sin votante, orden de llegada, fecha, comentarios, chapas ni nº de
--    recibos. No amplía las excepciones de autor (0030/0035) ni el vivo (0056/0069).
create function public.match_all_ratings(p_match uuid)
returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(t.k, t.scores), '{}'::jsonb)
    from (select r.target_id::text as k,
                 jsonb_agg(r.score order by r.score desc) as scores
            from public.ratings r
           where r.match_id = p_match
             and public.is_member()
             and public.results_visible(p_match)
           group by r.target_id, r.kind
          having count(*) >= public.anon_threshold()) t
$$;

revoke execute on function public.match_all_ratings(uuid) from public, anon;
grant execute on function public.match_all_ratings(uuid) to authenticated;

-- B) set_match_lineup (misma firma): el admin puede corregir titulares también con el partido
--    terminado. Resto igual que 0064. Los trofeos derivados de attendance.starter
--    (amigos_bronco, revocable) se recalculan en my_trophies.
create or replace function public.set_match_lineup(p_match uuid, p_slots jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_match public.matches;
  v_n int;
begin
  if not public.is_admin() then
    raise exception 'Solo el admin puede editar la alineación.';
  end if;
  -- Bloqueo del partido primero (patrón 0056).
  select * into v_match from public.matches where id = p_match for update;
  if not found or not v_match.published then
    raise exception 'Partido no encontrado o sin publicar.';
  end if;
  if p_slots is null or jsonb_typeof(p_slots) <> 'array' then
    raise exception 'Alineación no válida.';
  end if;
  v_n := jsonb_array_length(p_slots);
  if v_n > 7 then
    raise exception 'La alineación admite como máximo 7 titulares.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where jsonb_typeof(e) <> 'object' or jsonb_typeof(e->'player_id') <> 'string'
                 or jsonb_typeof(e->'x') <> 'number' or jsonb_typeof(e->'y') <> 'number') then
    raise exception 'Alineación no válida.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where (e->>'x')::numeric not between 0 and 100 or (e->>'y')::numeric not between 0 and 100) then
    raise exception 'Posición fuera del campo.';
  end if;
  if (select count(distinct e->>'player_id') from jsonb_array_elements(p_slots) e) <> v_n then
    raise exception 'Jugador repetido en la alineación.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where not exists (select 1 from public.attendance a
                                 where a.match_id = p_match and a.role = 'played'
                                   and a.player_id::text = e->>'player_id')
                and not exists (select 1 from public.match_signups s
                                 where s.match_id = p_match and s.signup_role = 'player'
                                   and s.status in ('approved', 'attended')
                                   and s.player_id::text = e->>'player_id')) then
    raise exception 'Solo pueden ser titulares los jugadores de la alineación.';
  end if;

  delete from public.match_lineup_positions where match_id = p_match;
  insert into public.match_lineup_positions (match_id, player_id, x, y)
  select p_match, (e->>'player_id')::uuid, round((e->>'x')::numeric)::smallint, round((e->>'y')::numeric)::smallint
    from jsonb_array_elements(p_slots) e;

  -- attendance_frozen (0025) permite cambiar starter aun con votos.
  update public.attendance a
     set starter = exists (select 1 from jsonb_array_elements(p_slots) e where e->>'player_id' = a.player_id::text)
   where a.match_id = p_match and a.role = 'played';
end $$;
revoke execute on function public.set_match_lineup(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.set_match_lineup(uuid, jsonb) to authenticated;
