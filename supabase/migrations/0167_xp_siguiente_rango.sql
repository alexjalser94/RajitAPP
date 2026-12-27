-- 0167 (v1.0.67): xp_profile daba «becario» (nivel 1) como siguiente rango en los niveles 90-99.
-- Cuerpo íntegro de 0159; solo cambia el saldo con el que se pide el nombre del rango del nivel 100.
-- create or replace conserva los permisos.
create or replace function public.xp_profile(p_player uuid default null)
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
        -- El 100 solo existe con el prestigio 10 completo: T(100) con menos prestigio ya es el nivel 1 del siguiente.
        cross join lateral public.xp_level(case when u.n = 100 then 29304 * 11
                                                else 100 * (u.n - 1) + 2 * (u.n - 1) * (u.n - 2) end) r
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
