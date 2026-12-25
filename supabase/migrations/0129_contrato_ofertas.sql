-- 0129 (v1.0.29): evaluación anual y ofertas de renovación ficticias (spec §10-§13). Sin efectos reales ni en mercado.
-- * R = .50 S + .25 O + .15 F + .10 A (nulos fuera, pesos renormalizados). Solo temporada certificada Y revelada.
-- * contract_offers: una por jugador y temporada evaluada. Caducidad y contrato firmado se DERIVAN (sin cron).
-- * R, componentes y motivos solo al dueño; a terceros solo el tipo de contrato tras responder o caducar.
-- * Sin lectura de tablas de voto (S sale de global_score; F de contract_series).

create table public.contract_offers (
  id uuid primary key default gen_random_uuid(),
  season_id smallint not null references public.seasons on delete cascade,  -- temporada EVALUADA
  player_id uuid not null references public.players on delete cascade,
  offer_type text not null check (offer_type in ('blindado', 'estrella', 'confianza', 'estandar', 'observacion',
                                                 'prueba', 'ultima_oportunidad', 'supervivencia', 'practicas')),
  r numeric,
  components jsonb not null,
  rules_version smallint not null,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected')),
  offered_at timestamptz not null default now(),
  expires_at timestamptz not null,
  responded_at timestamptz,
  unique (season_id, player_id)
);
alter table public.contract_offers enable row level security;
revoke all on public.contract_offers from public, anon, authenticated;

create function public.contract_renewal_r(p_s numeric, p_o numeric, p_f numeric, p_a numeric) returns numeric
language sql immutable security definer set search_path = '' as $$
  select round(sum(x.w * x.v) / nullif(sum(x.w), 0), 4)
    from (values (0.50, p_s), (0.25, p_o), (0.15, p_f), (0.10, p_a)) x(w, v) where x.v is not null
$$;
revoke execute on function public.contract_renewal_r(numeric, numeric, numeric, numeric) from public, anon, authenticated;

-- Bandas §11.2 sobre R redondeado y premios §11.3 (Oro > Plata/Bronce > Plomo > Revelación). Sin muestra
-- suficiente no hay tipo extremo: estándar, o prácticas si es debutante.
create function public.contract_offer_type(p_r numeric, p_awards text[], p_eligible boolean, p_debut boolean) returns text
language sql immutable security definer set search_path = '' as $$
  with b as (
    select case
      when not p_eligible then case when p_debut then 'practicas' else 'estandar' end
      when p_r is null then 'estandar'
      when round(p_r) >= 90 then 'blindado'
      when round(p_r) >= 75 then 'estrella'
      when round(p_r) >= 65 then 'confianza'
      when round(p_r) >= 50 then 'estandar'
      when round(p_r) >= 40 then 'observacion'
      when round(p_r) >= 30 then 'prueba'
      when round(p_r) >= 15 then 'ultima_oportunidad'
      else 'supervivencia' end t
  )
  select case
    when 'balon_oro' = any (p_awards) then 'blindado'
    when p_awards && '{balon_plata,balon_bronce}'::text[] then case when b.t = 'blindado' then b.t else 'estrella' end
    when 'balon_plomo' = any (p_awards) then 'ultima_oportunidad'
    when 'revelacion' = any (p_awards) and b.t not in ('blindado', 'estrella') then 'confianza'
    else b.t end
  from b
$$;
revoke execute on function public.contract_offer_type(numeric, text[], boolean, boolean) from public, anon, authenticated;

-- Interna. Llamar como miembro (results_visible lo exige). Idempotente: una tanda por temporada.
create function public.contract_offers_generate() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  s record; w record; v_next timestamptz;
  v_min int := (public.museum_params()->>'min_matches')::int;
  v_pct numeric := (public.museum_params()->>'min_pct')::numeric;
begin
  if not public.is_member() then return; end if;
  for s in
    select x.id, x.starts_on from public.seasons x
      join public.museum_certifications c on c.season_id = x.id
     where exists (select 1 from public.season_award_results r where r.season_id = x.id)
       and not exists (select 1 from public.season_award_results r where r.season_id = x.id and r.revealed_at is null)
       -- objetivos ya liquidados (o temporada sin objetivos)
       and (not exists (select 1 from public.season_goals g where g.season_id = x.id)
            or exists (select 1 from public.season_goal_settlements g where g.season_id = x.id))
       and not exists (select 1 from public.contract_offers o where o.season_id = x.id)
     order by x.starts_on
  loop
    select sw.d_from, sw.d_to, sw.team_matches into w from public.season_window(s.id) sw;
    select min(x.starts_on)::timestamp at time zone 'Europe/Madrid' into v_next
      from public.seasons x where x.starts_on > s.starts_on;

    insert into public.contract_offers (season_id, player_id, offer_type, r, components, rules_version, expires_at)
    with sm as materialized (
      select x.id, x.played_on from public.matches x
       where x.published and x.finished and not x.cancelled and public.results_visible(x.id)
         and x.played_on >= w.d_from and x.played_on <= w.d_to
    ), att as ( -- misma asistencia que contract_series (0127): ausencia con motivo, fuera
      select a.player_id pid, true played from public.attendance a join sm on sm.id = a.match_id where a.role = 'played'
      union all
      select g.player_id, false from public.match_signups g join sm on sm.id = g.match_id
       where g.status = 'absent' and g.absence_reason is null
    ), aa as (
      select att.pid, 100.0 * count(*) filter (where att.played) / count(*) a from att group by att.pid
    ), gs as (
      select g.player_id pid, g.s,
             g.matches >= greatest(v_min, ceil(v_pct * w.team_matches)) eligible
        from public.global_score(w.d_from, w.d_to) g
    ), ff as (
      select distinct on (c.player_id) c.player_id pid, c.f from public.contract_series(s.id) c
       order by c.player_id, c.ord desc
    ), oo as ( -- objetivos definitivos v1 y v2: anulados y sin resolver fuera
      select g.player_id pid, count(*) filter (where g.result = 'completed') done, count(*) valid
        from public.season_goals g
       where g.season_id = s.id and g.result in ('completed', 'failed') group by g.player_id
    )
    select s.id, p.id,
           public.contract_offer_type(x.r, aw.keys, coalesce(gs.eligible, false), debut.d),
           x.r,
           jsonb_build_object('s', round(sv.s, 2), 'o', round(100.0 * oo.done / oo.valid, 2), 'f', round(ff.f, 2),
                              'a', round(aa.a, 2), 'o_done', oo.done, 'o_valid', oo.valid,
                              'reduced', not coalesce(gs.eligible, false), 'awards', to_jsonb(aw.keys)),
           1,
           case when v_next > now() then least(now() + interval '7 days', v_next) else now() + interval '7 days' end
      from public.players p
      left join gs on gs.pid = p.id
      left join aa on aa.pid = p.id
      left join ff on ff.pid = p.id
      left join oo on oo.pid = p.id
      cross join lateral (select case when gs.eligible then gs.s end s) sv
      cross join lateral (select public.contract_renewal_r(sv.s, 100.0 * oo.done / oo.valid, ff.f, aa.a) r) x
      cross join lateral (
        select coalesce(array_agg(r.award_key order by r.award_key), '{}') keys from public.season_award_results r
         where r.season_id = s.id and r.revealed_at is not null and p.id = any (r.winner_ids)
           and r.award_key in ('balon_oro', 'balon_plata', 'balon_bronce', 'revelacion', 'balon_plomo')) aw
      cross join lateral (
        select not exists (select 1 from public.attendance a join public.matches m on m.id = a.match_id
                            where a.player_id = p.id and a.role = 'played' and m.played_on < w.d_from) d) debut
     where p.active and not p.pending and p.user_id is not null
       and (gs.pid is not null or aa.pid is not null)
    on conflict (season_id, player_id) do nothing;
  end loop;
end $$;
revoke execute on function public.contract_offers_generate() from public, anon, authenticated;

-- Cuelga de contract_sync (press_generate / press_generate_full) sin copiar su cuerpo.
alter function public.contract_sync() rename to contract_sync_state;
create function public.contract_sync() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.contract_sync_state();
  begin
    perform public.contract_offers_generate();
  exception when others or query_canceled then raise warning 'contract_sync: ofertas % %', sqlstate, sqlerrm;
  end;
end $$;
revoke execute on function public.contract_sync() from public, anon, authenticated;

-- Última oferta del jugador. Dueño: informe completo. Terceros: solo el tipo firmado, tras responder o caducar.
create function public.player_contract_offer(p_player uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid; v_pid uuid; o public.contract_offers; v_label text; v_start date;
  n_label text; n_start date; v_status text; v_signed text; v_base jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_me := public.me();
  v_pid := coalesce(p_player, v_me);
  select c.* into o from public.contract_offers c join public.seasons s on s.id = c.season_id
   where c.player_id = v_pid order by s.starts_on desc limit 1;
  if o.id is null then return null; end if;
  select s.label, s.starts_on into v_label, v_start from public.seasons s where s.id = o.season_id;
  select s.label, s.starts_on into n_label, n_start from public.seasons s
   where s.starts_on > v_start order by s.starts_on limit 1;
  v_status := case when o.status = 'pending' and now() > o.expires_at then 'expired' else o.status end;
  -- Quien ya no está en el equipo no tiene contrato nuevo.
  if v_status <> 'pending' and exists (select 1 from public.players p where p.id = v_pid and p.active and not p.pending) then
    v_signed := case when v_status = 'accepted' then o.offer_type
                     when o.offer_type = 'practicas' then 'practicas' else 'estandar' end;
  end if;
  v_base := jsonb_build_object('season', v_label, 'next', n_label, 'signed', v_signed,
                               'active', coalesce(current_date >= n_start, false));
  if v_pid is distinct from v_me then
    return case when v_signed is not null then v_base || '{"own":false}'::jsonb end;
  end if;
  return v_base || jsonb_build_object('own', true, 'id', o.id, 'type', o.offer_type, 'r', o.r,
                                      'components', o.components, 'status', v_status, 'expires_at', o.expires_at);
end $$;
revoke execute on function public.player_contract_offer(uuid) from public, anon, authenticated;
grant execute on function public.player_contract_offer(uuid) to authenticated;

create function public.contract_offer_respond(p_offer uuid, p_accept boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare o public.contract_offers;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_accept is null then raise exception 'Respuesta no válida.'; end if;
  select * into o from public.contract_offers c where c.id = p_offer and c.player_id = public.me() for update;
  if o.id is null then raise exception 'Esa oferta no existe.'; end if;
  if o.status <> 'pending' then raise exception 'Ya respondiste a esta oferta.'; end if;
  if now() > o.expires_at then raise exception 'La oferta ha caducado.'; end if;
  update public.contract_offers c
     set status = case when p_accept then 'accepted' else 'rejected' end, responded_at = now()
   where c.id = o.id;
end $$;
revoke execute on function public.contract_offer_respond(uuid, boolean) from public, anon, authenticated;
grant execute on function public.contract_offer_respond(uuid, boolean) to authenticated;
