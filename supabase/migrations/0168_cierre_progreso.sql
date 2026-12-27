-- 0168 (v1.0.69): cierre de las specs 17-21. Arreglos de la revisión final; sin tablas ni excepciones de anonimato.

-- 1. xp_expected: = 0158 salvo la XP de votar.
-- * Un partido viejo sin terminar bloqueaba los lotes de todas las temporadas posteriores.
-- * Cada temporada paga UN lote de votos y lo abonado no se anula: reabrirla movía totales públicos por partido.
create or replace function public.xp_expected()
returns table (player_id uuid, key text, rule text, family text, amount int, match_id uuid, season_id smallint,
               effective_on date, trophy_key text, grade smallint)
language sql stable security definer set search_path = ''
-- como match_award_winners: todo se cruza por igualdad y las funciones se estiman en pocas filas
set enable_nestloop = off as $$
  with sw as materialized (select s.id, s.lo, s.hi, s.ends_on from public.season_windows() s
  ), mc as materialized ( -- partidos cerrados
    select m.id, m.played_on d, m.coach_player_id cp, m.goals_against ga,
           (select sw.id from sw where m.played_on >= sw.lo and m.played_on < sw.hi) sid
      from public.matches m
     where m.published and m.finished and not m.cancelled and m.voting_closes_at <= now()
  ), vis as materialized (select mc.* from mc join public.visible_match_ids() v(id) on v.id = mc.id
  ), lot as materialized (
    -- Lote de votos pendiente de abonar: temporada acabada (pasó su último día y no queda nada por jugar o votar desde el
    -- fin de la anterior) y nunca abonada. Su ventana es (fin anterior, fin], no [lo, hi): incluye los amistosos de verano.
    select w.id, w.ends_on
      from (select sw.id, sw.ends_on, coalesce(lag(sw.ends_on) over (order by sw.ends_on), '-infinity') prev from sw) w
     where w.ends_on < current_date
       and not exists (select 1 from public.matches m
             where not m.cancelled and m.played_on > w.prev and m.played_on <= w.ends_on
               and (not m.finished or coalesce(m.voting_closes_at > now(), false)))
       and not exists (select 1 from public.xp_entries x
             where x.rule = 'xp_vote' and x.voided_at is null and x.effective_on > w.prev and x.effective_on <= w.ends_on)
  ), sg as materialized (
    select m.id mid, m.d, m.sid, u.pid, u.rule
      from (select a.match_id, a.player_id pid, 'xp_play' rule from public.attendance a where a.role = 'played'
            union all select mc.id, mc.cp, 'xp_dt' from mc where mc.cp is not null
            union all select s.match_id, s.player_id, 'xp_spectator' from public.match_signups s
                       where s.signup_role = 'spectator' and s.status = 'attended') u
      join mc m on m.id = u.match_id
  ), ch as materialized (
    select c.match_id, u.pid, bool_or(c.winner_id = u.pid) won
      from public.challenge_results_core(null) c cross join lateral (values (c.sender_id), (c.receiver_id)) u(pid)
     where c.state in ('win', 'draw') group by c.match_id, u.pid
  ), fact (pid, key, rule, qty, mid, sid, d) as (
    -- Rol: uno por partido, el de más valor (el orden alfabético no decide: xp_play y xp_dt valen lo mismo).
    (select distinct on (sg.pid, sg.mid) sg.pid, 'role:' || sg.mid, sg.rule, 1, sg.mid, sg.sid, sg.d
       from sg order by sg.pid, sg.mid, array_position(array['xp_play', 'xp_dt', 'xp_spectator'], sg.rule))
    union all
    -- Voto ya abonado: se queda como está aunque la temporada se reabra o el partido se retire. Anular y reabonar
    -- cambiaría a la vez el total público de quienes votaron ese partido.
    select x.player_id, x.key, x.rule, 1, x.match_id, x.season_id, x.effective_on
      from public.xp_entries x where x.rule = 'xp_vote' and x.voided_at is null
    union all
    -- Lo no abonado va con el primer lote pendiente que lo cubra y cuenta en la temporada de ese lote: suelto, o sumado
    -- a una clasificación ya cerrada, delataría quién lo votó.
    select b.voter_id, 'vote:' || mc.id, 'xp_vote', 1, mc.id,
           (select l.id from lot l where l.ends_on >= mc.d order by l.ends_on limit 1), mc.d
      from public.ballots b join mc on mc.id = b.match_id
     where mc.d <= (select max(l.ends_on) from lot l)
       and not exists (select 1 from public.xp_entries x
             where x.player_id = b.voter_id and x.key = 'vote:' || mc.id and x.voided_at is null)
    union all
    select e.player_id, 'humo:' || vis.id, 'xp_humometer_entry', 1, vis.id, vis.sid, vis.d
      from public.match_expectations e join vis on vis.id = e.match_id
    union all
    select r.player_id, v.k || ':' || mc.id, v.rule, v.n, mc.id, mc.sid, mc.d
      from public.match_reports r join mc on mc.id = r.match_id
      cross join lateral (values ('goal', 'xp_goal', r.goals::int), ('assist', 'xp_assist', r.assists::int)) v(k, rule, n)
    union all
    select w.target_id, w.award::text || ':' || mc.id, 'xp_' || w.award::text, 1, mc.id, mc.sid, mc.d
      from public.match_award_winners() w join mc on mc.id = w.match_id where w.award in ('mvp', 'dandy')
    union all
    -- Como en los récords (0142): con dos porteros no se sabe de quién es.
    select g.pid, 'clean:' || mc.id, 'xp_clean_sheet', 1, mc.id, mc.sid, mc.d
      from (select a.match_id, (array_agg(a.player_id))[1] pid from public.attendance a
             where a.role = 'played' and a.goalkeeper group by a.match_id having count(*) = 1) g
      join mc on mc.id = g.match_id where mc.ga = 0
    union all
    select ch.pid, v.k || ':' || mc.id, v.rule, 1, mc.id, mc.sid, mc.d
      from ch join mc on mc.id = ch.match_id
      cross join lateral (values ('duel', 'xp_duel_complete', true), ('duelwin', 'xp_duel_win', ch.won)) v(k, rule, ok)
     where v.ok
    union all
    select a.player_id, 'mission:' || vis.id, case a.difficulty when 'facil' then 'xp_mission_easy' when 'media' then 'xp_mission_medium'
             when 'dificil' then 'xp_mission_hard' when 'legendaria' then 'xp_mission_legend' end, 1, vis.id, vis.sid, vis.d
      from public.mission_assignments a join vis on vis.id = a.match_id where a.settled_status = 'completed'
    union all
    -- Solo liquidados: hasta entonces cada uno es secreto para los demás, también el ya cobrado (0128).
    select g.player_id, 'goal_obj:' || g.season_id || ':' || g.slot,
           case g.difficulty when 'trivial' then 'xp_obj_trivial' when 'muy_facil' then 'xp_obj_very_easy' when 'facil' then 'xp_obj_easy'
             when 'media' then 'xp_obj_medium' when 'dificil' then 'xp_obj_hard' when 'legendaria' then 'xp_obj_legend' end,
           1, null, g.season_id, m.played_on
      from public.season_goals g
      join public.season_goal_settlements z on z.season_id = g.season_id and z.player_id = g.player_id
      left join public.season_goal_payments p on p.season_id = g.season_id and p.player_id = g.player_id and p.slot = g.slot
      left join public.matches m on m.id = coalesce(p.match_id, z.match_id)
     where g.result = 'completed'
    union all
    -- Los totales de trofeos y de cartas serían circulares. Lo de temporada y premios no pertenece a una jornada.
    select u.pid, 'record:' || e.key || ':' || mc.id, 'xp_record', 1,
           case when d.grain <> 'T' and d.section <> 'premios' then mc.id end, mc.sid, mc.d
      from public.record_events e join public.record_defs() d on d.key = e.key join mc on mc.id = e.match_id
      cross join lateral unnest(e.owners) u(pid)
     where (e.type in ('BROKEN', 'RECAPTURED') or (e.type = 'SELF_IMPROVED' and d.grain = 'P'))
       and not d.neg and not d.minor and d.section <> 'equipo' and e.key not in ('trofeos_total', 'cartas_tipos_total')
    union all
    -- Una por tipo. mvp, dandy y record_breaker ya los pagó el hecho; las negativas, 0.
    (select distinct on (c.player_id, c.edition) c.player_id, 'card:' || c.edition, 'xp_card_special', 1,
            case when c.edition not in ('potm', 'tots', 'futuras', 'balon_oro') then mc.id end, mc.sid, mc.d
       from public.card_editions() c join mc on mc.id = c.match_id
      where c.edition in ('modo_dios', 'on_fire', 'winter', 'moments', 'redencion', 'heroe', 'potm', 'tots', 'futuras',
                          'leyenda', 'balon_oro', 'agente_007', 'headliners')
      order by c.player_id, c.edition, c.played_on, c.jornada nulls last, c.match_id)
  ), q as (
    select f.pid, f.key, r.id rule, r.family, r.amount * f.qty amount, f.mid, f.sid::smallint sid, f.d, null::text tk, null::smallint grade
      from fact f join public.xp_rules() r on r.id = f.rule and r.active
    union all
    select t.player_id, 'trophy:' || t.trophy_key || case when t.grade = 0 then ':u' else ':g' || t.grade end, r.id, r.family,
           case when t.grade = 0 then public.rarity_xp(k.rarity)
                else public.grade_xp(public.rarity_xp(k.rarity), t.grade) - public.grade_xp(public.rarity_xp(k.rarity), t.grade - 1) end,
           t.match_id, t.season_id, t.effective_on, t.trophy_key, nullif(t.grade, 0)::smallint
      from public.trophy_milestones() t
      join public.trophies k on k.key = t.trophy_key and k.xp_policy = 'ELIGIBLE' and not k.negative
      join public.xp_rules() r on r.id = 'xp_trophy'
  )
  select q.pid, q.key, q.rule, q.family, q.amount, q.mid, q.sid, q.d, q.tk, q.grade
    from q join public.players p on p.id = q.pid and p.active and not p.pending
   where q.amount > 0
$$;

-- 2. Sobre de trofeo: evolved = ya se había visto y ha subido de grado (un primer desbloqueo puede nacer en Bronce o más).
drop function public.unseen_trophies();
create function public.unseen_trophies()
returns table (key text, label text, emoji text, grade int, rarity text, evolved boolean)
language sql stable security definer set search_path = '' as $$
  select t.key, t.label, t.emoji, g.grade, t.rarity, pt.seen
    from public.player_trophies pt
    join public.trophies t on t.key = pt.trophy_key
    cross join lateral (select public.trophy_grade(greatest(1, count(*)::int), t.scale) grade from public.trophy_occurrences o
                         where o.player_id = pt.player_id and o.trophy_key = pt.trophy_key and o.voided_at is null) g
   where pt.player_id = public.me() and public.is_member() and (not pt.seen or g.grade > greatest(pt.seen_grade, 1)) -- Madera ya la cubre `seen`
   order by pt.unlocked_at, t.sort
$$;
revoke all on function public.unseen_trophies() from public, anon, authenticated;
grant execute on function public.unseen_trophies() to authenticated;

-- 3. «El rajador comprometido» sale solo de los votos propios: a terceros les diría cuánto ha votado.
update public.trophies set private = true where key = 'xp_voter';
