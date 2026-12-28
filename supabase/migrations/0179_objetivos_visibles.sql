-- RajitAPP 0179: cualquier miembro ve los objetivos de temporada de los demás (decisión del dueño, 28/12; sustituye la
-- privacidad de los automáticos de 0102). `goals` = activos/firmados de la temporada vigente con meta, progreso y premio.
-- Sin void_reason ni baseline (goal_slot_json p_own = false) y sin las opciones ofrecidas (status 'offered').
-- Solo lectura (stable): no materializa, liquida ni paga. El progreso sale de goal_progress (datos ya visibles).

create or replace function public.player_goal_commitment(p_player uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_s int;
  v_cur jsonb;
  v_goals jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  v_s := (select cs.id from public.current_season() cs);
  -- Con la vigente ya liquidada salen solo como boletín (history).
  if not exists (select 1 from public.season_goal_settlements s where s.season_id = v_s and s.player_id = p_player) then
    select jsonb_agg(public.goal_slot_json(g, p.value, p.projection, p.state, false)
                       || jsonb_build_object('committed_at', g.committed_at) order by g.slot)
      into v_goals
      from public.season_goals g
      left join public.goal_progress(v_s, p_player) p on p.slot = g.slot
     where g.season_id = v_s and g.player_id = p_player and g.status in ('active', 'signed');
  end if;
  if exists (select 1 from public.season_goals g
              where g.season_id = v_s and g.player_id = p_player and g.slot = 5 and g.status = 'signed') then
    select public.goal_slot_json(g, p.value, p.projection, p.state, false) || jsonb_build_object('committed_at', g.committed_at)
      into v_cur
      from public.season_goals g
      left join public.goal_progress(v_s, p_player) p on p.slot = 5
     where g.season_id = v_s and g.player_id = p_player and g.slot = 5;
  end if;
  return jsonb_build_object(
    'current', v_cur,
    'goals', coalesce(v_goals, '[]'::jsonb),
    'history', coalesce((
      select jsonb_agg(jsonb_build_object(
               'season_id', s.season_id, 'season', w.label, 'grade', s.grade, 'total', s.total, 'bonus', s.bonus,
               'completed', s.completed, 'valid', s.valid,
               'goals', (select jsonb_agg(public.goal_slot_json(g, g.value, g.value, g.result, false) order by g.slot)
                           from public.season_goals g
                          where g.season_id = s.season_id and g.player_id = s.player_id and g.status in ('active', 'signed')))
             order by w.starts_on desc)
        from public.season_goal_settlements s
        join public.season_windows() w on w.id = s.season_id
       where s.player_id = p_player), '[]'::jsonb));
end $$;
revoke all on function public.player_goal_commitment(uuid) from public, anon, authenticated;
grant execute on function public.player_goal_commitment(uuid) to authenticated;
