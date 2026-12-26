-- RajitAPP 0149 (v1.0.49, fase F14): 21 premios votados (spec 08 §10): 8 de Fama y 13 de Vergüenza.
-- Solo cambian las claves (gala_params y CHECK de gala_votes, a la vez, más lib/museum.ts). El resto de la gala es 0101:
-- recibo y voto separados y borrados al cerrar, voto DEFINITIVO, ningún recuento. Los votados no pagan (0148).

-- Con una votación abierta o pendiente de recuento, los premios nuevos saldrían desiertos o a medias: se aborta.
do $$
begin
  if exists (select 1 from public.gala_sessions s where s.votes_closed_at is null and s.votes_open_at <= now()) then
    raise exception 'Hay una votación de gala abierta: ciérrala antes de aplicar 0149.';
  end if;
end $$;

alter table public.gala_votes
  drop constraint gala_votes_award_key_check,
  add constraint gala_votes_award_key_check check (award_key in (
    'infravalorado', 'capitan_sin_brazalete', 'companero_perfecto', 'sacrificado', 'alma_vestuario', 'fichaje_sonado',
    'showman', 'leyenda_temporada',
    'rey_del_humo', 'var_humano', 'balon_es_mio', 'excusas', 'sobrevalorado', 'entrenador_sin_licencia', 'ultimo_elegido',
    'messi_calentamiento', 'guardiola_bar', 'youtube_fc', 'fichaje_de_su_padre', 'cristiano_mercadillo', 'premio_retirate'));

create or replace function public.gala_params() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"version":2,"min_votes":5,"vote_days":7,"speech_max":500,"max_shared":3,"max_nominees":5,
    "keys":["infravalorado","capitan_sin_brazalete","companero_perfecto","sacrificado","alma_vestuario","fichaje_sonado",
      "showman","leyenda_temporada",
      "rey_del_humo","var_humano","balon_es_mio","excusas","sobrevalorado","entrenador_sin_licencia","ultimo_elegido",
      "messi_calentamiento","guardiola_bar","youtube_fc","fichaje_de_su_padre","cristiano_mercadillo","premio_retirate"],
    "shame":["rey_del_humo","var_humano","balon_es_mio","excusas","sobrevalorado","entrenador_sin_licencia","ultimo_elegido",
      "messi_calentamiento","guardiola_bar","youtube_fc","fichaje_de_su_padre","cristiano_mercadillo","premio_retirate"]}'::jsonb
$$;
revoke execute on function public.gala_params() from public, anon, authenticated;
