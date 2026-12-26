-- RajitAPP 0148 (v1.0.48): euros de la gala (spec 08 §12, fase F13): ±25/15/10/5/2 € de los premios anuales automáticos.
-- * Importe congelado en season_award_results.pay al certificar, desde la lista blanca museum_pay(). Lo no listado y todo
--   premio votado = 0. Certificaciones anteriores a esta migración: 0 aunque se recertifiquen (museum_certifications.pays).
-- * Paga SOLO con la gala terminada (gala_sessions.finished_at): ni revelar en directo ni certificar mueven el valor, así
--   que el mercado, los récords y las noticias no adelantan ganadores. Compartido = importe íntegro para cada titular.
-- * Ancla = último partido de la temporada premiada: cambia su valor final; la siguiente sigue empezando en 100.
-- * El ledger sigue derivado: la PK (temporada, premio) es la idempotencia; terminar dos veces no paga dos veces.
-- * Suelo: la gala es un paso propio de market_run, tras todo lo demás: final = max(0, previo + suma de premios).
-- * goal_metrics_at mide el valor PREVIO a la gala: reliquidar objetivos después no los cumple con dinero de la gala.
-- * certify_season falla si los objetivos se podían liquidar y no se han liquidado (el trigger de 0103 solo avisa).
-- * Sin excepción de anonimato: ninguna tabla de votos ni nº de votos.
-- * Redefinidas: certify_season (= 0147), goal_extras, goal_paid y market_extras_other (= 0139), market_run (= 0124),
--   goal_metrics_at (= 0102) y museum_award_json (= 0100).

alter table public.season_award_results add column pay numeric not null default 0,
  add constraint season_award_results_vote_unpaid check (source = 'auto' or pay = 0);
alter table public.museum_certifications add column pays boolean not null default false;
alter table public.museum_certifications alter column pays set default true;

-- Lista blanca con signo: un premio nuevo no paga hasta que se añada aquí.
create function public.museum_pay() returns jsonb
language sql immutable security definer set search_path = '' as $$
  select '{"balon_oro":25,"balon_plata":15,"balon_bronce":10,"balon_plomo":-25,"balon_madera":-15,"balon_carton":-10,
    "bota_oro":10,"guante_seda":10,"rey_mvp":10,"dandy_oro":10,"revelacion":10,"cono_oro":-10,"fraude_anual":-10,
    "el_incondicional":5,"el_regular":5,"hombre_moda_ano":5,
    "paciente_cronico":-5,"agente_doble_ano":-5,"carnicero_ano":-5,"bocazas":-5,
    "killer_oro":2,"mago_oro":2,"muro_oro":2,"guardiola_oro":2,"pulmon_oro":2,"mesias":2,"companero_ideal":2,"pulpo_oro":2,
    "manos_oro":2,"animador_ano":2,"iman_oro":2,
    "mediocentro_decorativo":-2,"bota_hormigon":-2,"coladero_oro":-2,"fantasma_oro":-2,"escopeta_oro":-2,"bateria_chino":-2,
    "guante_mantequilla":-2,"bocachancla_oro":-2,"mecha_oro":-2,"desastre_ano":-2,"iman_mierda":-2}'::jsonb
$$;
revoke all on function public.museum_pay() from public, anon, authenticated;

-- Única fuente de los pagos de la gala. season_window una vez por temporada. No lee el mercado: sin recursión.
create function public.annual_money_rows()
returns table (season_id smallint, award_key text, player_id uuid, match_id uuid, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  with s as materialized (
    select g.season_id, w.last_match
      from public.gala_sessions g cross join lateral public.season_window(g.season_id) w
     where g.finished_at is not null and w.last_match is not null
       and exists (select 1 from public.season_award_results r where r.season_id = g.season_id and r.pay <> 0)
  )
  select r.season_id, r.award_key, p.id, s.last_match, md5('annual:' || r.season_id || ':' || r.award_key)::uuid, r.pay
    from s join public.season_award_results r on r.season_id = s.season_id
    cross join lateral unnest(r.winner_ids) u(pid)
    join public.players p on p.id = u.pid
   where r.source = 'auto' and r.pay <> 0 and r.revealed_at is not null
$$;
revoke all on function public.annual_money_rows() from public, anon, authenticated;

create or replace function public.goal_extras()
returns table (player_id uuid, match_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select x.player_id, x.match_id, sum(x.d)
    from (select s.player_id, s.match_id, s.total d from public.season_goal_settlements s
           where s.total <> 0 and not s.paid_separately
          union all
          select p.player_id, p.match_id, p.amount from public.season_goal_payments p
          union all
          select mm.player_id, mm.match_id, mm.delta from public.month_money_rows() mm
          union all
          select am.player_id, am.match_id, am.delta from public.annual_money_rows() am) x
   group by 1, 2
$$;
revoke all on function public.goal_extras() from public, anon, authenticated;

create or replace function public.goal_paid(p_from date, p_to date) returns table (player_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select e.player_id, e.delta
    from (select s.player_id, s.match_id, s.total delta from public.season_goal_settlements s
           where s.total <> 0 and not s.paid_separately
          union all
          select p.player_id, p.match_id, p.amount from public.season_goal_payments p
          union all
          select mm.player_id, mm.match_id, mm.delta from public.month_money_rows() mm
          union all
          select am.player_id, am.match_id, am.delta from public.annual_money_rows() am) e
    join public.matches m on m.id = e.match_id and m.finished and not m.cancelled
   where m.played_on >= coalesce(p_from, '-infinity'::date) and m.played_on <= coalesce(p_to, 'infinity'::date)
$$;
revoke all on function public.goal_paid(date, date) from public, anon, authenticated;

create or replace function public.market_extras_other(p_year int)
returns table (player_id uuid, match_id uuid, source text, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select r.player_id, r.match_id, 'mission', r.assignment_id, r.reward
    from public.mission_results(null) r
    join public.matches m on m.id = r.match_id
   -- revealed = terminado, no cancelado y results_visible (calculado una vez por partido).
   where r.state = 'completed' and r.revealed and r.reward > 0
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  -- 0103: pago de objetivos (0102). Lee una TABLA (goal_settle borra las filas de su temporada antes de medir):
  -- sin recursión market_extras -> objetivos -> market_ledger.
  select s.player_id, s.match_id, 'goal', s.id, s.total
    from (select x.player_id, x.match_id, x.id, x.total from public.season_goal_settlements x where not x.paid_separately
          union all
          select p.player_id, p.match_id, p.id, p.amount from public.season_goal_payments p) s
    join public.matches m on m.id = s.match_id
   where s.total <> 0 and m.finished and not m.cancelled
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  -- 0123: Humómetro (solo reglas v2 con nota real). perf_rows directa, una vez por llamada, y no humo_rows (más cara);
  -- mismo importe que humo_rows.delta (lo exige humometro_test.sql). No toca el mercado: sin recursión.
  select e.player_id, e.match_id, 'humo', e.match_id, z.d
    from public.match_expectations e
    join public.matches m on m.id = e.match_id and m.published and m.finished
    join public.perf_rows() p on p.match_id = e.match_id and p.player_id = e.player_id
    cross join lateral (select public.humo_delta(p.score - e.rating) d) z
   where e.rules_version >= 2 and z.d <> 0
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  -- 0139: ±pay de Jugador/Paquete del Mes. Lee solo la TABLA congelada (nunca month_awards): sin recursión.
  select x.player_id, x.match_id, 'monthly', x.ref_id, x.delta
    from public.month_money_rows() x
    join public.matches m on m.id = x.match_id
   where m.finished and not m.cancelled
     and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  -- 0148: premios de la gala ya terminada. Lee solo TABLAS congeladas (nunca museum_compute): sin recursión.
  select x.player_id, x.match_id, 'annual', x.ref_id, x.delta
    from public.annual_money_rows() x
    join public.matches m on m.id = x.match_id
   where m.finished and not m.cancelled
     and (p_year is null or extract(year from m.played_on) = p_year)
$$;
revoke all on function public.market_extras_other(int) from public, anon, authenticated;

-- Pasada única del mercado (= 0124) con la gala como último paso y value_pre.
drop function public.market_run(int);
create function public.market_run(p_year int)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, value_after numeric,
               avg_score numeric, challenge_id uuid, paid numeric, value_pre numeric)
language plpgsql stable security definer set search_path = '' as $$
declare
  v record;
  v_sid smallint;
  v_match uuid;
  v_vals jsonb := '{}';  -- valor actual por jugador (sin clave = 100)
  v_net jsonb := '{}';   -- cobrado o pagado en retos v2 del partido en curso
  v_val numeric(10,2);
  v_paid numeric(10,2);
begin
  for v in
    with w as materialized (
      select r.challenge_id, r.match_id, r.stake, c.rules_version >= 2 v2, r.winner_id win,
             case when r.winner_id = r.sender_id then r.receiver_id else r.sender_id end los
        from public.challenge_results_core(null) r
        join public.challenges c on c.id = r.challenge_id
        join public.matches m on m.id = r.match_id
       where r.state = 'win' and (p_year is null or extract(year from m.played_on) = p_year)
    ), o as (
      select e.player_id, e.match_id, coalesce(sum(e.delta) filter (where not e.gala), 0) d,
             coalesce(sum(e.delta) filter (where e.gala), 0) gala
        from (select x.player_id, x.match_id, x.delta, x.source = 'annual' gala from public.market_extras_other(p_year) x
              union all
              select u.pid, w.match_id, u.d, false from w
               cross join lateral (values (w.win, w.stake), (w.los, -w.stake)) u(pid, d) where not w.v2) e
       group by e.player_id, e.match_id
    ), mv as materialized (
      select z.*, (z.match_id, z.player_id) in (select w.match_id, w.win from w where w.v2
                                                union all select w.match_id, w.los from w where w.v2) v2
        from (select coalesce(s.player_id, o.player_id) player_id, coalesce(s.match_id, o.match_id) match_id,
                     coalesce(s.delta, 0) sport, coalesce(o.d, 0) rest, coalesce(o.gala, 0) gala, s.avg_score
                from public.market_moves_sport(p_year) s
                full join o on o.player_id = s.player_id and o.match_id = s.match_id) z
    ), st as (
      select mv.match_id, 1 stage, mv.player_id, null::uuid rival, null::uuid challenge_id, mv.sport amount,
             null::numeric total, null::numeric avg_score, 0::numeric gala from mv where mv.v2
      union all
      select w.match_id, 2, w.los, w.win, w.challenge_id, w.stake, null, null, 0 from w where w.v2
      union all
      select mv.match_id, 3, mv.player_id, null, null, case when mv.v2 then mv.rest else mv.sport + mv.rest end,
             mv.sport + mv.rest + mv.gala, mv.avg_score, mv.gala from mv
    )
    select st.*, m.jornada::int jor, m.played_on pon, sw.id sid
      from st
      join public.matches m on m.id = st.match_id and m.published and m.finished and not m.cancelled
      left join public.season_windows() sw on m.played_on >= sw.lo and m.played_on < sw.hi
     order by m.played_on, m.jornada nulls last, m.id, st.stage, st.challenge_id, st.player_id
  loop
    if v.sid is distinct from v_sid then v_vals := '{}'; v_sid := v.sid; end if;
    if v.match_id is distinct from v_match then v_net := '{}'; v_match := v.match_id; end if;
    v_val := coalesce((v_vals->>v.player_id::text)::numeric, 100);
    player_id := v.player_id; match_id := v.match_id; jornada := v.jor; played_on := v.pon;
    if v.stage = 2 then
      v_paid := least(v.amount, v_val);
      v_vals := v_vals || jsonb_build_object(v.player_id::text, v_val - v_paid,
                                             v.rival::text, coalesce((v_vals->>v.rival::text)::numeric, 100) + v_paid);
      v_net := v_net || jsonb_build_object(v.player_id::text, coalesce((v_net->>v.player_id::text)::numeric, 0) - v_paid,
                                           v.rival::text, coalesce((v_net->>v.rival::text)::numeric, 0) + v_paid);
      delta := -v_paid; value_after := v_val - v_paid; avg_score := null; challenge_id := v.challenge_id; paid := v_paid; value_pre := null;
      return next;
      continue;
    end if;
    v_val := greatest(0, v_val + v.amount);
    value_pre := v_val;  -- valor previo a la gala
    v_val := greatest(0, v_val + v.gala);
    v_vals := v_vals || jsonb_build_object(v.player_id::text, v_val);
    if v.stage = 3 then
      delta := v.total + coalesce((v_net->>v.player_id::text)::numeric, 0); value_after := v_val;
      avg_score := v.avg_score; challenge_id := null; paid := null;
      return next;
    end if;
  end loop;
end $$;
revoke all on function public.market_run(int) from public, anon, authenticated;

create or replace function public.goal_metrics_at(p_matches uuid[], p_players uuid[], p_metrics text[], p_cuts int[])
returns table (player_id uuid, metric text, cut int, value numeric)
language sql stable security definer set search_path = '' as $$
  with mo as materialized (
    select u.id match_id, u.ord::int ord from unnest(p_matches) with ordinality u(id, ord)
  ), cut as materialized (
    select distinct c from unnest(p_cuts) c
  ), att as materialized (
    select a.player_id, a.match_id, mo.ord, a.starter, r.goals, r.assists, r.red_card, r.own_goals, r.match_id is not null has_rep
      from public.attendance a
      join mo on mo.match_id = a.match_id
      left join public.match_reports r on r.match_id = a.match_id and r.player_id = a.player_id
     where a.role = 'played' and a.player_id = any(p_players)
  ), fs as materialized (
    select f.player_id, f.match_id, mo.ord, f.score, f.n, f.mvp, f.dandy
      from public.form_series() f
      join mo on mo.match_id = f.match_id
     where (p_metrics is null or p_metrics && array['mvp', 'dandy', 'nota_media']
            or exists (select 1 from unnest(p_metrics) x where x like 'chapa\_%'))
       and f.player_id = any(p_players)
  ), br as materialized (
    select b.target_id player_id, fs.ord, b.badge_key, sum(b.n)::numeric n
      from public.badge_rows() b
      join fs on fs.match_id = b.match_id and fs.player_id = b.target_id
     where (p_metrics is null or exists (select 1 from unnest(p_metrics) x where x like 'chapa\_%'))
     group by 1, 2, 3
  ), chap as (
    select substr(c.metric, 7) badge_key, c.metric from public.goal_catalog() c where c.kind = 'reduce'
  ), ev (player_id, metric, ord, x) as materialized (  -- sumas por partido de las fuentes caras (una vez)
    select s.player_id, 'delta_sport', mo.ord, s.delta
      from public.market_moves_sport(null) s join mo on mo.match_id = s.match_id
     where (p_metrics is null or 'delta_sport' = any(p_metrics)) and s.player_id = any(p_players)
    union all
    select r.winner_id, 'retos', mo.ord, 1
      from public.challenge_results(null) r join mo on mo.match_id = r.match_id
     where (p_metrics is null or 'retos' = any(p_metrics)) and r.state = 'win' and r.winner_id = any(p_players)
    union all
    select r.player_id, v.k, mo.ord, 1
      from public.mission_results(null) r join mo on mo.match_id = r.match_id
      cross join lateral (values ('misiones'), ('misiones_leg')) v(k)
     where (p_metrics is null or p_metrics && array['misiones', 'misiones_leg'])
       and r.revealed and r.state = 'completed' and r.player_id = any(p_players)
       and (v.k = 'misiones' or r.difficulty = 'legendaria')
  ), val as materialized (
    select l.player_id, mo.ord, l.value_pre value_after  -- sin los premios de la gala
      from public.market_run(null) l join mo on mo.match_id = l.match_id
     where l.challenge_id is null and (p_metrics is null or 'valor' = any(p_metrics)) and l.player_id = any(p_players)
  ), pm as materialized (  -- por jugador y partido: elegible (desde su alta) y falta por lesión
    select p.id player_id, mo.ord, m.played_on >= pl.created_at::date elig,
           exists (select 1 from public.match_signups s
                    where s.player_id = p.id and s.match_id = mo.match_id and s.absence_reason = 'lesion') les
      from unnest(p_players) p(id) join public.players pl on pl.id = p.id
      cross join mo join public.matches m on m.id = mo.match_id
  )
  select p.id, k.k, cut.c,
         case k.k when '_played' then (select count(*) from att where att.player_id = p.id and att.ord <= cut.c)
                  when '_reports' then (select count(*) from att where att.player_id = p.id and att.ord <= cut.c and att.has_rep)
                  when '_eligible' then (select count(*) from pm where pm.player_id = p.id and pm.ord <= cut.c and pm.elig)
                  else (select count(*) from pm where pm.player_id = p.id and pm.ord <= cut.c and pm.les) end::numeric
    from unnest(p_players) p(id) cross join cut
    cross join (values ('_played'), ('_eligible'), ('_lesion'), ('_reports')) k(k)
  union all
  select att.player_id, v.k, cut.c, sum(v.x)
    from att join cut on att.ord <= cut.c
    cross join lateral (values ('partidos', 1), ('titular', coalesce(att.starter, false)::int),
                               ('goles', coalesce(att.goals, 0)), ('asistencias', coalesce(att.assists, 0)),
                               ('ga', coalesce(att.goals, 0) + coalesce(att.assists, 0)),
                               ('rojas', coalesce(att.red_card::int, 0)), ('propia', coalesce(att.own_goals, 0))) v(k, x)
   where v.k in ('partidos', 'titular') or att.has_rep
   group by 1, 2, 3
  union all
  select fs.player_id, v.k, fs.c, v.x
    from (select fs.player_id, cut.c, count(*) filter (where fs.mvp) mvp, count(*) filter (where fs.dandy) dandy,
                 avg(fs.score) avg_score, sum(fs.n) n
            from fs join cut on fs.ord <= cut.c group by 1, 2) fs
    cross join lateral (values ('mvp', fs.mvp::numeric), ('dandy', fs.dandy::numeric),
                               ('nota_media', round(fs.avg_score, 2)), ('_ratings', fs.n::numeric)) v(k, x)
  union all
  select t.player_id, chap.metric, t.c,
         round(coalesce((select sum(br.n) from br where br.player_id = t.player_id and br.badge_key = chap.badge_key
                           and br.ord <= t.c), 0) / t.n, 4)
    from (select fs.player_id, cut.c, sum(fs.n)::numeric n from fs join cut on fs.ord <= cut.c
           group by 1, 2 having sum(fs.n) > 0) t
    cross join chap
  union all
  select ev.player_id, ev.metric, cut.c, sum(ev.x) from ev join cut on ev.ord <= cut.c group by 1, 2, 3
  union all
  select val.player_id, 'valor', cut.c, max(val.value_after) from val join cut on val.ord <= cut.c group by 1, 3
$$;
revoke execute on function public.goal_metrics_at(uuid[], uuid[], text[], int[]) from public, anon, authenticated;

create or replace function public.certify_season(p_season int) returns int
language plpgsql security definer set search_path = '' as $$
declare
  v_w record;
  v_n int;
begin
  if not public.is_admin() then raise exception 'Solo el admin.' using errcode = '42501'; end if;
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

create or replace function public.museum_award_json(p_season int, p_key text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('key', r.award_key, 'source', r.source, 'sort', r.sort, 'shame', r.shame,
                            'revealed', r.revealed_at is not null)
         || case when public.museum_nominees_visible(p_season)
                 then jsonb_build_object('nominees', public.museum_people(r.nominee_ids)) else '{}'::jsonb end
         || case when r.revealed_at is not null
                 then jsonb_build_object('winners', public.museum_people(r.winner_ids),
                                         'deserted', cardinality(r.winner_ids) = 0,
                                         'speeches', public.museum_speeches(p_season, r.award_key))
                      || case when r.source = 'auto' and r.metric is not null
                              then jsonb_build_object('metric', r.metric) else '{}'::jsonb end
                      || case when r.pay <> 0 then jsonb_build_object('pay', r.pay) else '{}'::jsonb end
                 else '{}'::jsonb end
    from public.season_award_results r
   where r.season_id = p_season and r.award_key = p_key
$$;
revoke execute on function public.museum_award_json(int, text) from public, anon, authenticated;

-- Balance de la gala por jugador con premios de dinero: previo + premios + ajuste de suelo = final. null hasta terminarla.
create function public.season_balance(p_season int) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.gala_sessions g where g.season_id = p_season and g.finished_at is not null) then return null; end if;
  return (
    with a as materialized (
      select x.player_id, x.match_id, sum(x.delta) total,
             jsonb_agg(jsonb_build_object('key', x.award_key, 'delta', x.delta) order by x.delta desc, x.award_key) awards
        from public.annual_money_rows() x where x.season_id = p_season group by x.player_id, x.match_id
    )
    select coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'display_name', p.display_name, 'before', r.value_pre,
                                                 'awards', a.awards, 'total', a.total,
                                                 'floor', r.value_after - r.value_pre - a.total, 'after', r.value_after)
                              order by a.total desc, p.display_name, p.id), '[]'::jsonb)
      from a join public.players p on p.id = a.player_id
      join public.market_run(null) r on r.player_id = a.player_id and r.match_id = a.match_id and r.challenge_id is null
  );
end $$;
revoke all on function public.season_balance(int) from public, anon, authenticated;
grant execute on function public.season_balance(int) to authenticated;
