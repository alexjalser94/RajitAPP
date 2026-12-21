-- 0079: estados del mercado en base 100. La inyección de 0077 fue aditiva (+90 € a todos), así que
-- todos los umbrales de market_status se desplazan +90 € (no x10): cada jugador conserva el estado
-- que tenía con base 10. Misma firma, volatilidad, comparaciones y permisos que 0040.
create or replace function public.market_status(p_value numeric)
returns text language sql immutable set search_path = '' as $$
  select case
    when p_value > 190 then 'Patrimonio de la humanidad'
    when p_value >= 170 then 'Candidato al Balón de Oro'
    when p_value >= 150 then 'Galáctico municipal'
    when p_value >= 130 then 'Jugador franquicia'
    when p_value >= 115 then 'Titular indiscutible'
    when p_value >= 105 then 'Futbolista de barrio'
    when p_value >= 100 then 'Cono con ficha federativa'
    when p_value >= 95 then 'Paquete certificado'
    when p_value >= 92 then 'Transferible'
    else 'Exfutbolista'
  end
$$;
revoke execute on function public.market_status(numeric) from public, anon, authenticated;
grant execute on function public.market_status(numeric) to authenticated;
