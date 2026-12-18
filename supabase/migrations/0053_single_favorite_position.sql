-- Una sola posicion favorita. complete_profile y update_profile validan con check_profile,
-- asi que basta redefinirla (misma firma, conserva permisos). Sin backfill: los perfiles con
-- varias posiciones se mantienen hasta que se editen (la primera es la favorita).
create or replace function public.check_profile(p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql immutable set search_path = '' as $$
begin
  if p_positions is null or cardinality(p_positions) <> 1 or array_position(p_positions, null) is not null then
    raise exception 'Elige una sola posición favorita.';
  end if;
  if p_avatar_path is null then raise exception 'la foto es obligatoria'; end if;
end $$;
