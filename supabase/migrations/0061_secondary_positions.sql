-- RajitAPP 0061: posición favorita + secundarias (sustituye la regla de 0053). Entre 1 y 3 posiciones,
-- sin repetidas ni nulas; la primera de players.positions es la favorita. Misma firma, aplica a
-- complete_profile y update_profile. Sin backfill.
create or replace function public.check_profile(p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql immutable set search_path = '' as $$
begin
  if p_positions is null or cardinality(p_positions) not between 1 and 3
     or array_position(p_positions, null) is not null
     or (select count(distinct x) from unnest(p_positions) x) <> cardinality(p_positions) then
    raise exception 'Elige entre 1 y 3 posiciones; la primera es tu favorita.';
  end if;
  if p_avatar_path is null then raise exception 'la foto es obligatoria'; end if;
end $$;
