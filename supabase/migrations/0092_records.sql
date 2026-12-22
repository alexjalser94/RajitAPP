-- 0092 (A6 Récords históricos): libro de récords DERIVADO (no se guarda nada), solo sobre datos ya visibles.
-- * Fuentes: perf_rows()/form_series() (0091: k >= 3 y votación cerrada), match_reports, attendance, matches (publicados,
--   terminados y no cancelados), market_ledger/market_moves/market_moves_sport (0089) y challenge_ranking (0090).
--   Jamás lee ratings/award_votes/month_votes; sin autor ni nº de recibos. Sin disciplina ni portero (registro no fiable
--   todavía), sin % de votos ni recuentos de votos. Dueños: solo jugadores activos y no pendientes. Cada fuente cara
--   (market_ledger, market_moves, market_moves_sport, form_series, challenge_ranking) se materializa una vez.
-- * Reglas: empate = copropiedad (todos los que alcanzan la marca); igualar no bate (times_broken solo cuenta mejoras
--   estrictas después de la primera marca); sin marca si todos están a 0; la ausencia ni suma ni corta rachas (solo
--   cuentan partidos con dato: jugados; goles/asistencias solo con informe, no registrado != 0).
-- * En rachas cada partido de la racha es un evento (7 seguidos = marca 7), así que ampliar la racha propia cuenta como batir.
-- * Orden canónico de partidos: (played_on, jornada nulls last, id). Constantes en records_params() (interna).
-- * Interna sin grant: records_params. RPC a miembros: records_book() -> jsonb [{key, dir, value, times_broken, holders[]}]
--   (times_broken null en acumulados y retos; holders = {player_id (null en equipo), match_id, jornada, played_on}).
--   Etiquetas, secciones y orden viven en lib/records.ts.

create function public.records_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"note_hi":8,"note_lo":5}'::jsonb
$$;
revoke execute on function public.records_params() from public, anon, authenticated;

create function public.records_book() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_res jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  with prm as (select public.records_params() p),
  ms as materialized (
    select m.id match_id, m.played_on, m.jornada::int jornada, m.goals_for, m.goals_against,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id)::int mo
      from public.matches m where m.published and m.finished and not m.cancelled
  ), ok as materialized (
    -- Dueños válidos: jugadores activos y no pendientes.
    select p.id from public.players p where p.active and not p.pending
  ), led as materialized (select * from public.market_ledger(null)
  ), mv as materialized (select * from public.market_moves(null)
  ), mvs as materialized (select * from public.market_moves_sport(null)
  ), fs as materialized (select * from public.form_series()
  ), cr as materialized (select * from public.challenge_ranking()
  ), pr as materialized (
    select x.* from fs x join ms on ms.match_id = x.match_id  -- form_series trae las columnas de perf_rows
  ), pl as materialized (
    select a.player_id, ms.match_id, ms.mo, ms.goals_for gf, ms.goals_against ga, r.goals, r.assists
      from public.attendance a
      join ms on ms.match_id = a.match_id
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
     where a.role = 'played'
  ), fl as (
    select 'racha_goles' k, player_id, match_id, mo, goals > 0 flag from pl where goals is not null
    union all select 'racha_asistencias', player_id, match_id, mo, assists > 0 from pl where assists is not null
    union all select 'racha_victorias', player_id, match_id, mo, gf > ga from pl
    union all select 'racha_nota_alta', x.player_id, x.match_id, ms.mo, x.score >= (prm.p->>'note_hi')::numeric
                from pr x join ms using (match_id) cross join prm
    union all select 'racha_nota_baja', x.player_id, x.match_id, ms.mo, x.score < (prm.p->>'note_lo')::numeric
                from pr x join ms using (match_id) cross join prm
    union all select 'racha_mvp', x.player_id, x.match_id, ms.mo, x.mvp from pr x join ms using (match_id)
    union all select 'racha_nvp', x.player_id, x.match_id, ms.mo, x.vaya from pr x join ms using (match_id)
  ), fr as (
    select fl.*, row_number() over (partition by k, player_id order by mo) rn from fl
  ), tr as (
    select fr.*, fr.rn - row_number() over (partition by k, player_id order by mo) isl from fr where flag
  ), run as (
    select k, player_id, match_id, (row_number() over (partition by k, player_id, isl order by mo))::numeric v from tr
  ), ev as (
    select 'goles_partido' k, 1 dir, player_id, match_id, goals::numeric v from pl where goals > 0
    union all select 'asistencias_partido', 1, player_id, match_id, assists::numeric from pl where assists > 0
    union all select 'ga_partido', 1, player_id, match_id, (goals + assists)::numeric from pl where goals + assists > 0
    union all select 'nota_max', 1, player_id, match_id, score from pr
    union all select 'nota_min', -1, player_id, match_id, score from pr
    union all select 'chapas_pos', 1, player_id, match_id, pos::numeric from pr where pos > 0
    union all select 'chapas_neg', 1, player_id, match_id, neg::numeric from pr where neg > 0
    union all select k, 1, player_id, match_id, v from run
    union all select 'victoria_max', 1, null, match_id, (goals_for - goals_against)::numeric from ms where goals_for > goals_against
    union all select 'derrota_max', 1, null, match_id, (goals_against - goals_for)::numeric from ms where goals_against > goals_for
    union all select 'goles_favor', 1, null, match_id, goals_for::numeric from ms where goals_for > 0
    union all select 'goles_contra', 1, null, match_id, goals_against::numeric from ms where goals_against > 0
    union all select 'mercado_max', 1, player_id, match_id, value_after from led
    union all select 'mercado_min', -1, player_id, match_id, value_after from led
    union all select 'mercado_subida', 1, player_id, match_id, delta from mv where delta > 0
    union all select 'mercado_caida', -1, player_id, match_id, delta from mv where delta < 0
    union all select 'mercado_subida_sport', 1, player_id, match_id, delta from mvs where delta > 0
    union all select 'mercado_caida_sport', -1, player_id, match_id, delta from mvs where delta < 0
    union all select 'forma_max', 1, player_id, match_id, f from fs where f is not null
  ), e as (
    select ev.*, ms.mo, ms.played_on, ms.jornada, ev.v * ev.dir sv from ev join ms using (match_id)
     where ev.player_id is null or ev.player_id in (select id from ok)
  ), bm as (
    select k, mo, max(sv) b from e group by k, mo
  ), pv as (
    select k, b, max(b) over (partition by k order by mo rows between unbounded preceding and 1 preceding) prev from bm
  ), best as (
    select pv.k, max(pv.b) b, count(*) filter (where pv.prev is not null and pv.b > pv.prev)::int broken,
           (select max(e.dir) from e where e.k = pv.k) dir
      from pv group by pv.k
  ), hold as (
    select distinct on (e.k, coalesce(e.player_id::text, e.match_id::text))
           e.k, e.player_id, e.match_id, e.played_on, e.jornada, e.mo
      from e join best on best.k = e.k and e.sv = best.b
     order by e.k, coalesce(e.player_id::text, e.match_id::text), e.mo
  ), acc as (
    select 'goles_total' k, player_id, sum(goals)::numeric v from pl where goals is not null group by player_id
    union all select 'asistencias_total', player_id, sum(assists)::numeric from pl where assists is not null group by player_id
    union all select 'partidos_total', player_id, count(*)::numeric from pl group by player_id
    union all select 'mvp_total', player_id, count(*) filter (where mvp)::numeric from pr group by player_id
    union all select 'dandy_total', player_id, count(*) filter (where dandy)::numeric from pr group by player_id
    union all select 'nvp_total', player_id, count(*) filter (where vaya)::numeric from pr group by player_id
    union all select 'retos_ganados', player_id, wins::numeric from cr
    union all select 'retos_balance', player_id, net from cr
  ), accb as (
    select k, max(v) b from acc where v > 0 and player_id in (select id from ok) group by k
  )
  select coalesce(jsonb_agg(j order by j->>'key'), '[]'::jsonb) into v_res from (
    select jsonb_build_object('key', best.k, 'dir', case when best.dir = 1 then 'max' else 'min' end,
             'value', best.b * best.dir, 'times_broken', best.broken,
             'holders', (select jsonb_agg(jsonb_build_object('player_id', h.player_id, 'match_id', h.match_id,
                                    'jornada', h.jornada, 'played_on', h.played_on) order by h.mo, h.player_id)
                           from hold h where h.k = best.k)) j
      from best
    union all
    select jsonb_build_object('key', accb.k, 'dir', 'max', 'value', accb.b, 'times_broken', null,
             'holders', (select jsonb_agg(jsonb_build_object('player_id', a.player_id) order by a.player_id)
                           from acc a where a.k = accb.k and a.v = accb.b and a.player_id in (select id from ok)))
      from accb
  ) q(j);
  return v_res;
end $$;
revoke execute on function public.records_book() from public, anon;
grant execute on function public.records_book() to authenticated;
