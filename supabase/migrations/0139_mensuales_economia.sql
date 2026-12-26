-- RajitAPP 0139 (v1.0.39): premios mensuales con dinero (spec 10, fase F4): +5 € Jugador del Mes, -5 € Paquete del Mes.
-- * Solo meses desde press_state.awards_pay_from (2027-01-01); los anteriores, pay = 0. El importe queda congelado en la
--   fila del mes. Compartido = importe íntegro para cada titular. Parar pagos: awards_pay_from = 'infinity'.
-- * El ledger sigue derivado: la PK del mes es la idempotencia; corregir el ganador (month_resettle) ajusta el valor solo.
-- * Sin excepción de anonimato: solo resultados mensuales ya congelados y orígenes de mercado de partidos visibles.
-- * goal_extras/goal_paid = «pagos que no son del partido» (objetivos + mensual): récords, noticias y Museo los restan.
-- * Redefinidas: phase_c_freeze (= 0138), goal_extras, goal_paid y market_extras_other (= 0128).

alter table public.month_award_results add column pay numeric not null default 0;
alter table public.press_state add column awards_pay_from date not null default '2027-01-01';

-- Tarifa vigente para un mes aún sin congelar.
create function public.month_pay(p_month date) returns numeric
language sql stable security definer set search_path = '' as $$
  select case when p_month >= s.awards_pay_from then 5 else 0 end::numeric from public.press_state s where s.id
$$;
revoke all on function public.month_pay(date) from public, anon, authenticated;

-- Única fuente de los pagos mensuales, desde la fila congelada.
create function public.month_money_rows()
returns table (month date, player_id uuid, match_id uuid, ref_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select r.month, p.id, r.last_match, md5('monthly:' || r.month::text)::uuid,
         case when a->>'key' = 'paquete' then -r.pay else r.pay end
    from public.month_award_results r
    cross join lateral jsonb_array_elements(r.awards) a
    cross join lateral jsonb_array_elements(a->'holders') h
    join public.players p on p.id = (h->>'player_id')::uuid
   where r.pay <> 0 and r.last_match is not null and a->>'key' in ('mejor_puntuacion', 'paquete')
$$;
revoke all on function public.month_money_rows() from public, anon, authenticated;

create or replace function public.phase_c_freeze() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_m date;
  v_j jsonb;
  v_today date := (now() at time zone 'Europe/Madrid')::date;
begin
  if not public.is_member() then return; end if;
  -- Meses acabados sin congelar con todo terminado y la votación cerrada (mismas condiciones que 'final' en
  -- month_awards): así no se llama a month_awards en cada pasada para un mes que aún no puede cerrarse.
  for v_m in
    select x.mo from (
      select date_trunc('month', m.played_on)::date mo,
             bool_and(m.finished and coalesce(m.voting_closes_at <= now(), true)) done,
             bool_or(m.published and m.finished) pub
        from public.matches m where not m.cancelled group by 1) x
     where x.done and x.pub and (x.mo + interval '1 month')::date <= v_today
       and not exists (select 1 from public.month_award_results r where r.month = x.mo)
     order by x.mo
  loop
    v_j := public.month_awards(v_m);
    if v_j->>'status' = 'final' then
      insert into public.month_award_results (month, awards, top3, pay, last_match)
      values (v_m, coalesce(v_j->'awards', '[]'::jsonb), coalesce(v_j->'top3', '[]'::jsonb), public.month_pay(v_m),
              (select m.id from public.matches m
                where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
                  and m.played_on >= v_m and m.played_on < (v_m + interval '1 month')::date
                order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1))
      on conflict (month) do nothing;
    end if;
  end loop;

  -- Leyendas: solo si desde la última comprobación se hizo visible algún partido o se reveló algún premio.
  if exists (select 1 from public.matches m, public.press_state s
              where m.published and m.finished and not m.cancelled
                and m.voting_closes_at > s.legend_check and m.voting_closes_at <= now())
     or exists (select 1 from public.season_award_results r, public.press_state s where r.revealed_at > s.legend_check) then
    update public.press_state set legend_check = now() where id; -- WHERE obligatorio (pg_safeupdate)
    insert into public.legend_unlocks (player_id, legend_key, shame, match_id, played_on)
    select l.player_id, l.legend_key, l.shame, l.match_id, l.played_on from public.legend_rows() l
    on conflict (player_id, legend_key) do nothing;
  end if;
end $$;
revoke execute on function public.phase_c_freeze() from public, anon, authenticated;

create or replace function public.goal_extras()
returns table (player_id uuid, match_id uuid, delta numeric)
language sql stable security definer set search_path = '' as $$
  select x.player_id, x.match_id, sum(x.d)
    from (select s.player_id, s.match_id, s.total d from public.season_goal_settlements s
           where s.total <> 0 and not s.paid_separately
          union all
          select p.player_id, p.match_id, p.amount from public.season_goal_payments p
          union all
          select mm.player_id, mm.match_id, mm.delta from public.month_money_rows() mm) x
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
          select mm.player_id, mm.match_id, mm.delta from public.month_money_rows() mm) e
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
$$;
revoke all on function public.market_extras_other(int) from public, anon, authenticated;

-- Corrige un mes ya congelado (p. ej. tras arreglar un acta): recalcula ganadores y conserva pay.
create function public.month_resettle(p_month date) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_j jsonb;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_j := public.month_awards(p_month);
  if v_j->>'status' is distinct from 'final' then
    raise exception 'Ese mes aún tiene partidos o votaciones por cerrar.';
  end if;
  update public.month_award_results r
     set awards = coalesce(v_j->'awards', '[]'::jsonb), top3 = coalesce(v_j->'top3', '[]'::jsonb),
         last_match = (select m.id from public.matches m
                        where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
                          and m.played_on >= p_month and m.played_on < (p_month + interval '1 month')::date
                        order by m.played_on desc, m.jornada desc nulls first, m.id desc limit 1)
   where r.month = p_month;
  if not found then raise exception 'Ese mes no está congelado.'; end if;
end $$;
revoke all on function public.month_resettle(date) from public, anon, authenticated;
grant execute on function public.month_resettle(date) to authenticated;

-- Dinero del mes para /mes: tarifa y, si ya está congelado, quién cobra o paga (los titulares congelados).
create function public.month_money(p_month date) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return jsonb_build_object(
    'pay', coalesce((select r.pay from public.month_award_results r where r.month = p_month), public.month_pay(p_month), 0),
    'frozen', exists (select 1 from public.month_award_results r where r.month = p_month),
    'holders', (select coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'display_name', p.display_name,
                                                             'delta', x.delta) order by x.delta desc, p.display_name), '[]'::jsonb)
                  from public.month_money_rows() x join public.players p on p.id = x.player_id
                 where x.month = p_month));
end $$;
revoke all on function public.month_money(date) from public, anon, authenticated;
grant execute on function public.month_money(date) to authenticated;

-- Trazabilidad del valor: por partido y origen (sport/challenge/mission/goal/humo/monthly). Suma = delta del ledger,
-- salvo a terceros (objetivos sin liquidar ocultos).
create function public.player_market_moves(p_player uuid)
returns table (match_id uuid, source text, delta numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query
    select x.match_id, x.source, sum(x.delta)
      from (select s.match_id, 'sport'::text source, s.delta from public.market_moves_sport(null) s
             where s.player_id = p_player
            union all
            select e.match_id, e.source, e.delta from public.market_extras(null) e
             where e.player_id = p_player
               -- A terceros no: pagos de objetivos (season_goal_payments) de temporadas sin liquidar (AGENTS.md, 0102).
               and (p_player = public.me() or not exists (
                     select 1 from public.season_goal_payments g
                      where g.id = e.ref_id and not exists (select 1 from public.season_goal_settlements s
                             where s.season_id = g.season_id and s.player_id = g.player_id)))) x
      join public.matches m on m.id = x.match_id and m.published and m.finished and not m.cancelled
     where x.delta <> 0
     group by x.match_id, x.source;
end $$;
revoke all on function public.player_market_moves(uuid) from public, anon, authenticated;
grant execute on function public.player_market_moves(uuid) to authenticated;
