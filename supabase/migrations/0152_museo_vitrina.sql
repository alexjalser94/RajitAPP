-- RajitAPP 0152 (v1.0.52): vitrina del Museo (spec 08 §14-15, fase F15).
-- * Vitrina de cada jugador (player_showcase), premio destacado propio (set_showcase) y rankings históricos
--   (palmares_rankings). Fuente única: palmares_rows(), SOLO premios revelados: a media gala no adelanta ganadores,
--   ni nominados ni cuántos premios faltan. Mensuales siempre aparte; las selecciones (7 y 7) no suman premios.
-- * Leyendas especiales: Doble Nacionalidad, Ave Fénix de los Balones, Caída del Imperio y Fundador. Van en
--   legend_special_rows() y NO en legend_rows(): todo lo que sale de ella se congela en legend_unlocks, y una leyenda
--   positiva de ahí da contrato vitalicio, carta Icono y trofeo (Fundador se los daría a toda la plantilla).
-- * Turista Internacional, inactiva: no se publica quién falta por viaje.
-- * No lee votos ni recibos, no mueve dinero y no enseña nº de votos.

-- Un premio destacado por jugador. Solo por RPC.
create table public.museum_showcase (
  player_id uuid primary key references public.players(id) on delete cascade,
  season_id smallint not null,
  award_key text not null,
  updated_at timestamptz not null default now(),
  foreign key (season_id, award_key) references public.season_award_results(season_id, award_key) on delete cascade
);
alter table public.museum_showcase enable row level security;
revoke all on public.museum_showcase from public, anon, authenticated;

-- Una fila por jugador y premio REVELADO: ganado (won) o solo nominado. Incluye a quien ya no está en la plantilla.
create function public.palmares_rows()
returns table (player_id uuid, season_id smallint, label text, starts_on date, award_key text, source text, shame boolean,
               grp boolean, sort int, metric numeric, pay numeric, shared boolean, won boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, r.season_id, s.label, s.starts_on, r.award_key, r.source, r.shame,
         r.award_key in ('los_7_magnificos', 'los_7_jinetes'), r.sort,
         case when r.source = 'auto' then r.metric end, r.pay, cardinality(r.winner_ids) > 1, u.won
    from public.season_award_results r join public.seasons s on s.id = r.season_id
    cross join lateral (select w.pid, true from unnest(r.winner_ids) w(pid)
                        union all
                        select n.pid, false from unnest(r.nominee_ids) n(pid) where n.pid <> all (r.winner_ids)) u(pid, won)
    join public.players p on p.id = u.pid
   where r.revealed_at is not null
$$;
revoke all on function public.palmares_rows() from public, anon, authenticated;

create function public.legend_special_rows()
returns table (player_id uuid, legend_key text, shame boolean, value numeric, match_id uuid, played_on date)
language sql stable security definer set search_path = '' as $$
  with se as (select s.id, row_number() over (order by s.starts_on) n from public.seasons s),
  b as materialized (
    select r.player_id pid, r.award_key k, se.n from public.palmares_rows() r join se on se.id = r.season_id
     where r.won and r.award_key in ('balon_oro', 'balon_plomo')
  ),
  hit (pid, k, n) as (  -- temporada en que se completó por primera vez
    select o.pid, 'doble_nacionalidad', min(greatest(o.n, p.n))
      from b o join b p on p.pid = o.pid and p.k = 'balon_plomo' and p.n <> o.n where o.k = 'balon_oro' group by o.pid
    union all
    select y.pid, case y.k when 'balon_oro' then 'ave_fenix_balones' else 'caida_imperio' end, min(y.n)
      from b x join b y on y.pid = x.pid and y.k <> x.k and y.n = x.n + 1 group by y.pid, y.k
    union all  -- participó en la primera temporada; se concede al certificarla
    select u.pid, 'fundador', 1
      from se join public.museum_certifications c on c.season_id = se.id
      cross join lateral public.season_window(se.id) w
      join public.matches m on m.published and m.finished and not m.cancelled and m.played_on between w.d_from and w.d_to
      cross join lateral (select a.player_id from public.attendance a where a.match_id = m.id
                          union select m.coach_player_id) u(pid)
     where se.n = 1 and u.pid is not null group by u.pid
  )
  select h.pid, h.k, h.k = 'caida_imperio', 1::numeric, w.last_match, m.played_on
    from hit h join se on se.n = h.n
    cross join lateral public.season_window(se.id) w
    join public.players p on p.id = h.pid and not p.pending
    left join public.matches m on m.id = w.last_match
$$;
revoke all on function public.legend_special_rows() from public, anon, authenticated;

-- Cuerpo de 0100 + leyendas especiales (special = true, sin umbral).
create or replace function public.museum_legends() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (
    with prm as (select public.museum_params() p), lr as materialized (select * from public.legend_rows())
    select coalesce(jsonb_agg(jsonb_build_object(
             'key', l.key, 'shame', l.key in (select jsonb_array_elements_text(prm.p->'legend_shame')),
             'threshold', l.value::numeric,
             'holders', coalesce((
               select jsonb_agg(jsonb_build_object('player_id', lr.player_id, 'display_name', pl.display_name,
                                                   'avatar_path', pl.avatar_path, 'value', lr.value,
                                                   'match_id', lr.match_id, 'played_on', lr.played_on)
                                order by lr.played_on, pl.display_name)
                 from lr join public.players pl on pl.id = lr.player_id where lr.legend_key = l.key), '[]'::jsonb))
           ), '[]'::jsonb)
      from prm cross join lateral jsonb_each_text(prm.p->'legends') l
  ) || (
    select coalesce(jsonb_agg(x.j order by x.k), '[]'::jsonb) from (
      select sp.legend_key k, jsonb_build_object(
               'key', sp.legend_key, 'shame', bool_or(sp.shame), 'special', true, 'threshold', null,
               'holders', jsonb_agg(jsonb_build_object('player_id', sp.player_id, 'display_name', pl.display_name,
                                                       'avatar_path', pl.avatar_path, 'value', sp.value,
                                                       'match_id', sp.match_id, 'played_on', sp.played_on)
                                    order by sp.played_on, pl.display_name)) j
        from public.legend_special_rows() sp join public.players pl on pl.id = sp.player_id
       group by sp.legend_key) x
  );
end $$;
revoke execute on function public.museum_legends() from public, anon, authenticated;
grant execute on function public.museum_legends() to authenticated;

-- Mensuales ya congelados, con su signo. Nunca se suman a los anuales.
create function public.palmares_month_rows()
returns table (player_id uuid, month date, award_key text, shame boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, r.month, a->>'key', (c->>'neg')::boolean
    from public.month_award_results r
    cross join lateral jsonb_array_elements(r.awards) a
    cross join lateral jsonb_array_elements(a->'holders') h
    join lateral jsonb_array_elements(public.month_params()->'catalog') c on c->>'key' = a->>'key'
    join public.players p on p.id = (h->>'player_id')::uuid
$$;
revoke all on function public.palmares_month_rows() from public, anon, authenticated;

create function public.player_showcase(p_player uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (
    with r as materialized (select * from public.palmares_rows() x where x.player_id = p_player),
    mo as materialized (select * from public.palmares_month_rows() x where x.player_id = p_player)
    select jsonb_build_object(
      'positive', (select count(*) from r where r.won and not r.grp and not r.shame),
      'negative', (select count(*) from r where r.won and not r.grp and r.shame),
      'featured', (select jsonb_build_object('season_id', r.season_id, 'label', r.label, 'key', r.award_key)
                     from public.museum_showcase f join r on r.season_id = f.season_id and r.award_key = f.award_key and r.won
                    where f.player_id = p_player),
      'awards', (select coalesce(jsonb_agg(jsonb_build_object('season_id', r.season_id, 'label', r.label, 'key', r.award_key,
                                             'source', r.source, 'shame', r.shame, 'shared', r.shared)
                                           || case when r.metric is not null then jsonb_build_object('metric', r.metric) else '{}'::jsonb end
                                           || case when r.pay <> 0 then jsonb_build_object('pay', r.pay) else '{}'::jsonb end
                                           order by r.starts_on desc, r.sort desc, r.award_key), '[]'::jsonb) from r where r.won),
      'nominations', (select coalesce(jsonb_agg(jsonb_build_object('season_id', r.season_id, 'label', r.label, 'key', r.award_key,
                                                  'shame', r.shame)
                                                order by r.starts_on desc, r.sort desc, r.award_key), '[]'::jsonb) from r where not r.won),
      -- legend_unlocks (congeladas): conserva las de quien ya no está en la plantilla y no recalcula el histórico.
      'legends', (select coalesce(jsonb_agg(jsonb_build_object('key', l.legend_key, 'shame', l.shame, 'played_on', l.played_on)
                                            order by l.played_on desc, l.legend_key), '[]'::jsonb)
                    from (select u.legend_key, u.shame, u.played_on from public.legend_unlocks u where u.player_id = p_player
                          union all
                          select s.legend_key, s.shame, s.played_on from public.legend_special_rows() s where s.player_id = p_player) l),
      'monthly', (select coalesce(jsonb_agg(jsonb_build_object('month', to_char(mo.month, 'YYYY-MM'), 'key', mo.award_key, 'shame', mo.shame)
                                            order by mo.month desc, mo.award_key), '[]'::jsonb) from mo),
      'balance', (select coalesce(jsonb_agg(jsonb_build_object('season_id', b.id, 'label', b.label, 'total', b.total)
                                            order by b.starts_on desc), '[]'::jsonb)
                    from (select s.id, s.label, s.starts_on, sum(a.delta) total
                            from public.annual_money_rows() a join public.seasons s on s.id = a.season_id
                           where a.player_id = p_player group by s.id, s.label, s.starts_on) b))
  );
end $$;
revoke all on function public.player_showcase(uuid) from public, anon, authenticated;
grant execute on function public.player_showcase(uuid) to authenticated;

-- Destacar un premio propio ya revelado; sin clave, lo quita. No cambia al ganador ni la carta visible.
create function public.set_showcase(p_season int default null, p_key text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_key is null then
    delete from public.museum_showcase f where f.player_id = v_me;
    return;
  end if;
  -- El mismo error si no existe, es de otro o sigue sin revelar: no confirma ganadores.
  if not exists (select 1 from public.palmares_rows() r
                  where r.player_id = v_me and r.won and r.season_id = p_season and r.award_key = p_key) then
    raise exception 'Ese premio no está en tu vitrina.';
  end if;
  insert into public.museum_showcase (player_id, season_id, award_key) values (v_me, p_season, p_key)
  on conflict (player_id) do update set season_id = excluded.season_id, award_key = excluded.award_key, updated_at = now();
end $$;
revoke all on function public.set_showcase(int, text) from public, anon, authenticated;
grant execute on function public.set_showcase(int, text) to authenticated;

-- Rankings históricos: puestos 1 a 5 con empates. monthly = true en los de premios del mes.
create function public.palmares_rankings() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return (
    with r as materialized (select * from public.palmares_rows() x where not x.grp),
    t as (
      select r.player_id pid, count(*) filter (where not r.shame) pos, count(*) filter (where r.shame) neg,
             count(*) filter (where r.award_key = 'balon_oro') oro, count(*) filter (where r.award_key = 'balon_plomo') plomo,
             count(distinct r.award_key) kinds, count(distinct r.award_key) filter (where not r.shame) pkinds
        from r where r.won group by r.player_id
    ),
    v (k, pid, n) as (
      select x.k, t.pid, x.n from t cross join lateral (values ('laureados', t.pos), ('condenados', t.neg), ('rey_museo', t.oro),
        ('emperador_cono', t.plomo), ('coleccionista', t.kinds), ('inmortal', t.pkinds), ('gloria_miseria', least(t.pos, t.neg))) x(k, n)
      union all
      select 'acaparador', g.pid, max(g.n) from (select r.player_id pid, count(*) n from r where r.won group by r.player_id, r.season_id) g group by g.pid
      union all
      select 'dinastia', g.pid, max(g.n) from (select r.player_id pid, count(*) n from r where r.won
                                                group by r.player_id, r.award_key having count(*) > 1) g group by g.pid
      union all
      select 'eterno_nominado', r.player_id, count(*) from r where not r.won group by r.player_id
      union all
      select case when mo.shame then 'mes_condenados' else 'mes_laureados' end, mo.player_id, count(*)
        from public.palmares_month_rows() mo group by mo.shame, mo.player_id
    ),
    rk as (select v.*, rank() over (partition by v.k order by v.n desc) pos from v where v.n > 0)
    select jsonb_agg(jsonb_build_object('key', d.k, 'monthly', d.k like 'mes\_%', 'rows', coalesce((
             select jsonb_agg(jsonb_build_object('player_id', p.id, 'display_name', p.display_name, 'avatar_path', p.avatar_path,
                                                 'value', rk.n, 'rank', rk.pos) order by rk.pos, p.display_name, p.id)
               from rk join public.players p on p.id = rk.pid where rk.k = d.k and rk.pos <= 5), '[]'::jsonb)) order by d.o)
      from unnest(array['laureados', 'condenados', 'rey_museo', 'emperador_cono', 'coleccionista', 'inmortal', 'acaparador',
                        'dinastia', 'eterno_nominado', 'gloria_miseria', 'mes_laureados', 'mes_condenados']) with ordinality d(k, o)
  );
end $$;
revoke all on function public.palmares_rankings() from public, anon, authenticated;
grant execute on function public.palmares_rankings() to authenticated;
