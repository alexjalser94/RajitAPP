-- RajitAPP 0150 (v1.0.50): dos arreglos del dinero de la gala (0148). Misma firma y mismos permisos.
-- * annual_money_rows: el ancla era season_window.last_match (exige results_visible). Un último partido sin quórum
--   sí mueve mercado, así que la gala caía antes y el suelo 0 se aplicaba mal. Ahora: último partido publicado,
--   terminado y no cancelado, en el orden de market_run.
-- * certify_season: sin fila en gala_sessions no había nada que bloquear para cruzarse con 'publish'. Bloquea además la
--   certificación (FOR UPDATE choca con el FOR KEY SHARE de la FK al insertar la gala), sin depender de que las FK de
--   season_award_results a seasons lo frenen.

create or replace function public.annual_money_rows()
returns table (season_id smallint, award_key text, player_id uuid, match_id uuid, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  with s as materialized (
    select g.season_id, l.id last_match
      from public.gala_sessions g cross join lateral public.season_window(g.season_id) w
     cross join lateral (select m.id from public.matches m
                          where m.published and m.finished and not m.cancelled
                            and m.played_on between w.d_from and w.d_to
                          order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1) l
     where g.finished_at is not null
       and exists (select 1 from public.season_award_results r where r.season_id = g.season_id and r.pay <> 0)
  )
  select r.season_id, r.award_key, p.id, s.last_match, md5('annual:' || r.season_id || ':' || r.award_key)::uuid, r.pay
    from s join public.season_award_results r on r.season_id = s.season_id
    cross join lateral unnest(r.winner_ids) u(pid)
    join public.players p on p.id = u.pid
   where r.source = 'auto' and r.pay <> 0 and r.revealed_at is not null
$$;
revoke all on function public.annual_money_rows() from public, anon, authenticated;

create or replace function public.certify_season(p_season int) returns int
language plpgsql security definer set search_path = '' as $$
declare
  v_w record;
  v_n int;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
  -- Sin fila de gala todavía: 'publish' la inserta y su FK pide FOR KEY SHARE sobre la certificación.
  -- Va antes que seasons: publish bloquea certificación y luego temporada; al revés habría deadlock.
  perform 1 from public.museum_certifications c where c.season_id = p_season for update;
  perform 1 from public.seasons s where s.id = p_season for update;
  if not found then raise exception 'Esa temporada no existe.'; end if;
  select * into v_w from public.season_window(p_season);
  -- La ventana debe estar cerrada: con la última temporada abierta (hasta infinity) los partidos futuros cambiarían
  -- el palmarés certificado. goal_settle (0102) usa el mismo criterio.
  if v_w.d_to = 'infinity'::date or v_w.d_to >= current_date then
    raise exception 'Crea antes la temporada siguiente.';
  end if;
  if v_w.ends_on >= current_date or exists (
       select 1 from public.matches m
        where not m.cancelled and m.played_on between v_w.d_from and v_w.d_to
          and (not m.finished or m.voting_closes_at > now())) then
    raise exception 'La temporada aún no ha terminado.';
  end if;
  -- Con la gala terminando a la vez, espera: si acaba antes, ya está publicado y no se recertifica.
  perform 1 from public.gala_sessions g where g.season_id = p_season for update;
  if exists (select 1 from public.season_award_results r where r.season_id = p_season and r.revealed_at is not null) then
    raise exception 'El Museo de esa temporada ya está publicado.';
  end if;
  -- Último mes congelado (y pagado) antes de la foto de mercado. Si falla, no se certifica.
  perform public.phase_c_freeze();
  perform public.records_cache_refresh();
  -- Antes de calcular: el trigger de la certificación liquida los objetivos (matrícula y repetidor).
  insert into public.museum_certifications (season_id, certified_at, certified_by)
  values (p_season, now(), public.me())
  on conflict (season_id) do update set certified_at = excluded.certified_at, certified_by = excluded.certified_by;
  -- El trigger captura los errores: sin esta comprobación, matrícula y repetidor saldrían desiertos para siempre.
  -- Sin objetivos o sin partidos que cuenten no hay nada que liquidar (mismo criterio que contract_offers_generate).
  if exists (select 1 from public.season_goals g where g.season_id = p_season)
     and not exists (select 1 from public.season_goal_settlements g where g.season_id = p_season)
     and exists (select 1 from public.goal_scope(p_season)) then
    raise exception 'No se han podido liquidar los objetivos de la temporada: no se certifica. Inténtalo de nuevo.';
  end if;
  delete from public.season_award_results r where r.season_id = p_season and r.source = 'auto';
  insert into public.season_award_results (season_id, award_key, source, winner_ids, nominee_ids, metric, sort, shame, pay)
  -- Los votados van desde 510 (0101): el bloque final (finale) siempre detrás, con el Plomo y el Oro al cierre.
  select p_season, c.award_key, 'auto', c.winner_ids, c.nominee_ids, c.metric, coalesce(o.ord::int * 5, 999)
           + case when (public.museum_params()->'finale') ? c.award_key then 600 else 0 end,
         c.award_key in (select jsonb_array_elements_text(public.museum_params()->'shame')),
         case when mc.pays then coalesce((public.museum_pay()->>c.award_key)::numeric, 0) else 0 end
    from public.museum_compute(p_season) c
    join public.museum_certifications mc on mc.season_id = p_season
    left join jsonb_array_elements_text(public.museum_params()->'sort') with ordinality o(key, ord) on o.key = c.award_key;
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke execute on function public.certify_season(int) from public, anon, authenticated;
grant execute on function public.certify_season(int) to authenticated;
