-- 0082: nueva escala de estados del mercado (base 100, suelo 0). Límite inferior inclusivo; reemplaza
-- 0079. Misma firma, volatilidad, search_path y permisos. Ninguna otra función usa nombres de estado.
create or replace function public.market_status(p_value numeric)
returns text language sql immutable set search_path = '' as $$
  select case
    when p_value >= 1000 then 'Jeque de los Zarrapas'
    when p_value >= 750 then 'El fútbol le debe una Champions'
    when p_value >= 600 then 'El elegido'
    when p_value >= 500 then 'Dios del fútbol municipal'
    when p_value >= 450 then 'Patrimonio de la humanidad'
    when p_value >= 400 then 'Patrimonio de Las Rozas'
    when p_value >= 350 then 'Leyenda de los Zarrapas'
    when p_value >= 300 then 'Balón de Oro municipal'
    when p_value >= 275 then 'Candidato al Balón de Oro'
    when p_value >= 250 then 'Ídolo de masas'
    when p_value >= 225 then 'Galáctico de Las Rozas'
    when p_value >= 200 then 'Estrella municipal'
    when p_value >= 180 then 'Jugador franquicia'
    when p_value >= 165 then 'Jugón de barrio'
    when p_value >= 150 then 'Revelación de la temporada'
    when p_value >= 140 then 'Titular indiscutible'
    when p_value >= 130 then 'Titular por méritos propios'
    when p_value >= 120 then 'Jugador aprovechable'
    when p_value >= 110 then 'Cumplidor municipal'
    when p_value >= 100 then 'Futbolista de barrio'
    when p_value >= 90 then 'Futbolista de dudosa calidad'
    when p_value >= 80 then 'Promesa estrellada'
    when p_value >= 70 then 'Calientabanquillos'
    when p_value >= 60 then 'Amigo del entrenador'
    when p_value >= 50 then 'Transferible'
    when p_value >= 40 then 'Fichaje de Temu'
    when p_value >= 30 then 'Paquete certificado'
    when p_value >= 20 then 'Cono con ficha federativa'
    when p_value >= 10 then 'Estorbo municipal'
    when p_value >= 0 then 'Exfutbolista'
    else 'Deuda para el club'
  end
$$;
revoke execute on function public.market_status(numeric) from public, anon, authenticated;
grant execute on function public.market_status(numeric) to authenticated;
