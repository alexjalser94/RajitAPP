-- 0159 (v1.0.59): lectura de XP, niveles y rangos (spec 18). Solo RPC de miembros sobre el libro de 0158.
-- * A terceros solo salen totales, nivel, prestigio y rango. Historial, desglose, última jornada, resumen y XP de
--   votar pendiente son del propio jugador (D1: nada público cambia al votar).
-- * El historial da el concepto y, de los trofeos, nombre, rareza y grado; nunca la condición.

-- 1. Internas. Saldo por jugador (total y de una temporada) y movimientos vigentes propios.
create function public.xp_totals(p_season smallint)
returns table (player_id uuid, total bigint, season_xp bigint)
language sql stable security definer set search_path = '' as $$
  select p.id, coalesce(sum(x.amount), 0)::bigint, coalesce(sum(x.amount) filter (where x.season_id = p_season), 0)::bigint
    from public.players p left join public.xp_entries x on x.player_id = p.id and x.voided_at is null
   where not p.pending
   group by p.id
$$;

-- ref = edición de la carta o clave del récord; el resto se explica con `rule`.
create function public.xp_own_rows()
returns table (key text, rule text, family text, amount int, ref text, label text, emoji text, rarity text, grade int,
               match_id uuid, jornada int, opponent text, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select x.key, x.rule, x.family, x.amount,
         case when x.family in ('cartas', 'records') then split_part(x.key, ':', 2) end,
         t.label, t.emoji, t.rarity, x.grade::int, x.match_id, m.jornada::int, m.opponent, x.season_id, x.effective_on
    from public.xp_entries x
    left join public.trophies t on t.key = x.trophy_key
    left join public.matches m on m.id = x.match_id
   where public.is_member() and x.player_id = public.me() and x.voided_at is null
$$;

-- 2. Perfil. El propio pone el libro al día antes de leer; si falla, se enseña lo que haya.
create function public.xp_profile(p_player uuid default null)
returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_player uuid := coalesce(p_player, v_me);
  v_season smallint;
  v_total bigint;
  v_season_xp bigint;
  v_seen int;
  v_out jsonb;
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if v_player = v_me then
    begin
      perform public.xp_sync();
    exception when others or query_canceled then
      raise warning 'xp_profile xp_sync: % %', sqlstate, sqlerrm;
    end;
  end if;
  select s.id into v_season from public.current_season() s;
  select t.total, t.season_xp into v_total, v_season_xp from public.xp_totals(v_season) t where t.player_id = v_player;
  if not found then return null; end if;

  select jsonb_build_object('player_id', v_player, 'total', v_total, 'season_id', v_season, 'season_xp', v_season_xp,
           'prestige', l.prestige, 'cycle_xp', l.cycle_xp, 'level', l.level, 'level_xp', l.level_xp,
           'next_cost', l.next_cost, 'rank', l.rank, 'maxed', l.maxed, 'next_rank', n.rank, 'next_rank_level', n.level)
    into v_out
    from public.xp_level(v_total) l
    left join lateral ( -- primer nivel de cada rango; el nombre lo pone xp_level
      select r.rank, r.level from unnest(array[5, 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100]) u(n)
        cross join lateral public.xp_level(100 * (u.n - 1) + 2 * (u.n - 1) * (u.n - 2)) r
       where u.n > l.level order by u.n limit 1) n on true;
  if v_player <> v_me then return v_out; end if;

  select g.seen_xp into v_seen from public.player_progress g where g.player_id = v_me;
  return v_out || jsonb_build_object(
    'seen_xp', v_seen,
    'summary', case when v_seen is null then
      coalesce((select jsonb_object_agg(f.family, f.xp) from (select r.family, sum(r.amount) xp from public.xp_own_rows() r
                 group by r.family) f), '{}'::jsonb) end,
    'last_match', (select jsonb_build_object('match_id', r.match_id, 'jornada', r.jornada, 'opponent', r.opponent,
                            'played_on', m.played_on, 'xp', sum(r.amount))
                     from public.xp_own_rows() r join public.matches m on m.id = r.match_id
                    group by r.match_id, r.jornada, r.opponent, m.played_on, m.kickoff
                    order by m.played_on desc, m.kickoff desc nulls last, r.match_id limit 1),
    -- Recibos propios todavía sin abonar (se pagan juntos al acabar la temporada).
    'pending_votes', (select count(*) * (select u.amount from public.xp_rules() u where u.id = 'xp_vote')
                        from public.ballots b join public.matches m on m.id = b.match_id and not m.cancelled
                       where b.voter_id = v_me
                         and not exists (select 1 from public.xp_own_rows() r where r.key = 'vote:' || b.match_id)));
end $$;

create function public.xp_history(p_season smallint default null, p_family text default null,
                                  p_limit int default 50, p_offset int default 0)
returns table (rule text, family text, amount int, ref text, label text, emoji text, rarity text, grade int,
               match_id uuid, jornada int, opponent text, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select r.rule, r.family, r.amount, r.ref, r.label, r.emoji, r.rarity, r.grade, r.match_id, r.jornada, r.opponent,
         r.season_id, r.effective_on
    from public.xp_own_rows() r
   where (p_season is null or r.season_id = p_season) and (p_family is null or r.family = p_family)
   order by r.effective_on desc nulls last, r.match_id, r.key
   limit least(greatest(coalesce(p_limit, 50), 1), 200) offset greatest(coalesce(p_offset, 0), 0)
$$;

create function public.xp_match(p_match uuid)
returns table (rule text, family text, amount int, ref text, label text, emoji text, rarity text, grade int)
language sql stable security definer set search_path = '' as $$
  select r.rule, r.family, r.amount, r.ref, r.label, r.emoji, r.rarity, r.grade
    from public.xp_own_rows() r where r.match_id = p_match
   order by r.amount desc, r.key
$$;

-- 3. Clasificaciones (cuentas activas). Los empates comparten puesto. En 'season', `xp` es la de esa temporada y el
-- nivel sigue siendo el global.
create function public.xp_rankings(p_scope text default 'history', p_season smallint default null)
returns table (pos int, player_id uuid, xp bigint, prestige int, level int, rank text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_scope is null or p_scope not in ('history', 'season', 'prestige') then
    raise exception 'clasificación no válida' using errcode = '22023';
  end if;
  return query
    with v as (
      select t.player_id, case when p_scope = 'season' then t.season_xp else t.total end xp, l.prestige, l.level, l.cycle_xp, l.rank
        from public.xp_totals(coalesce(p_season, (select s.id from public.current_season() s))) t
        join public.players p on p.id = t.player_id and p.active and p.user_id is not null
        cross join lateral public.xp_level(t.total) l
    )
    select (rank() over (order by case when p_scope = 'prestige' then v.prestige else v.xp end desc,
                                  case when p_scope = 'prestige' then v.level end desc,
                                  case when p_scope = 'prestige' then v.cycle_xp end desc))::int,
           v.player_id, v.xp, v.prestige, v.level, v.rank
      from v order by 1, v.player_id;
end $$;

-- Insignia junto a los nombres (también exmiembros).
create function public.xp_levels()
returns table (player_id uuid, prestige int, level int, rank text)
language sql stable security definer set search_path = '' as $$
  select t.player_id, l.prestige, l.level, l.rank
    from public.xp_totals(null) t cross join lateral public.xp_level(t.total) l
   where public.is_member()
$$;

-- 4. El resumen de XP nueva ya se ha visto.
create function public.mark_xp_seen()
returns void
language sql volatile security definer set search_path = '' as $$
  insert into public.player_progress (player_id, seen_xp)
  select t.player_id, t.total::int from public.xp_totals(null) t where t.player_id = public.me() and public.is_member()
  on conflict (player_id) do update set seen_xp = excluded.seen_xp
$$;

revoke all on function public.xp_totals(smallint), public.xp_own_rows(), public.xp_profile(uuid),
  public.xp_history(smallint, text, int, int), public.xp_match(uuid), public.xp_rankings(text, smallint),
  public.xp_levels(), public.mark_xp_seen() from public, anon, authenticated;
grant execute on function public.xp_profile(uuid), public.xp_history(smallint, text, int, int), public.xp_match(uuid),
  public.xp_rankings(text, smallint), public.xp_levels(), public.mark_xp_seen() to authenticated;
