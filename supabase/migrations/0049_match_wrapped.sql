-- Wrapped de un partido terminado: premios, nota media y chapas (solo objetivos con >= k
-- valoraciones, vía match_results_core), informe y valor de mercado tras el partido.
-- Sin comentarios, recibos, votantes ni instantáneas en vivo.
create function public.match_wrapped(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.matches;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches m where m.id = p_match and m.published and m.finished;
  if not found or not public.results_visible(p_match) then return null; end if;

  return jsonb_build_object(
    'match', jsonb_build_object('jornada', v_m.jornada, 'played_on', v_m.played_on, 'opponent', v_m.opponent,
                                'goals_for', v_m.goals_for, 'goals_against', v_m.goals_against, 'finished', v_m.finished),
    'awards', (
      select jsonb_build_object(
        'mvp', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'mvp'), '[]'),
        'vaya_dia', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'vaya_dia'), '[]'),
        'dandy', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'dandy'), '[]'))
      from public.match_award_winners(p_match, false) w join public.players p on p.id = w.target_id),
    'players', (
      with res as (
        select r.target_id, r.avg_score, r.n_ratings, r.badges
          from public.match_results_core(p_match, false) r where r.kind = 'player'
      ), led as (
        select l.player_id, l.match_id, l.value_after,
               l.value_after - coalesce(lag(l.value_after) over (partition by l.player_id
                 order by l.played_on, l.jornada nulls last, l.match_id), 10) as d
          from public.market_ledger(null) l
      )
      select coalesce(jsonb_agg(jsonb_build_object(
               'player_id', p.id, 'name', p.display_name, 'avatar_path', p.avatar_path, 'positions', p.positions,
               'avg_score', res.avg_score, 'n', res.n_ratings,
               'badges', coalesce((select jsonb_agg(jsonb_build_object('key', b.key, 'label', b.label, 'emoji', b.emoji,
                                                                      'n', (e.value)::int) order by (e.value)::int desc, b.key)
                                     from jsonb_each(res.badges) e join public.badges b on b.key = e.key), '[]'),
               'goals', coalesce(mr.goals, 0), 'assists', coalesce(mr.assists, 0),
               'yellow_cards', coalesce(mr.yellow_cards, 0), 'red_card', coalesce(mr.red_card, false),
               'market', case when led.player_id is not null then
                 jsonb_build_object('value_after', led.value_after, 'delta', led.d::numeric(10,2)) end)
             order by res.avg_score desc nulls last, p.display_name), '[]')
        from public.attendance a
        join public.players p on p.id = a.player_id
        left join res on res.target_id = a.player_id
        left join public.match_reports mr on mr.match_id = a.match_id and mr.player_id = a.player_id
        left join led on led.player_id = a.player_id and led.match_id = a.match_id
       where a.match_id = p_match and a.role = 'played')
  );
end $$;
revoke all on function public.match_wrapped(uuid) from public, anon, authenticated;
grant execute on function public.match_wrapped(uuid) to authenticated;
