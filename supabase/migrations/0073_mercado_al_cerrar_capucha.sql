-- 0073 (decidido por el dueño): el valor de mercado se mueve al cerrar el partido (finished).
-- market_moves (misma firma, interna, sin grant): lo que NO depende de votos (portería/goleada,
-- goles, chilenas, asistencias, penaltis parados, tarjetas del informe y -3 € por no venir) se aplica
-- con el partido publicado y terminado, sin esperar a results_visible. Lo que sale de votos (nota media,
-- MVP, Dandy, Vaya día y avg_score/forma) solo se suma con results_visible (votación cerrada y k).
-- El valor se deriva (no se guarda): un informe tardío en un partido cerrado lo cambia al guardarse.
-- market_ledger/market_values/market_value_history/match_wrapped leen esta función (sin cambios).
-- Backfill único de capucha_al_bus (seen = false: sale el sobre) para quien ya lo cumple; sigue siendo
-- revocable (my_trophies lo retira si cambian marcador o alineación).
create or replace function public.market_moves(p_year int default null)
returns table (player_id uuid, match_id uuid, jornada int, played_on date, delta numeric, avg_score numeric)
language sql stable security definer set search_path = '' as $$
  select a.player_id, m.id, m.jornada::int, m.played_on,
    (case
       when s.avg_score is null then 0
       when s.avg_score < 1 then -5 when s.avg_score < 3 then -3 when s.avg_score < 5 then -1
       when s.avg_score <= 6 then 0 when s.avg_score < 7 then 1 when s.avg_score < 8 then 2
       when s.avg_score < 9 then 3 when s.avg_score < 10 then 5 else 10 end
     + case when coalesce(s.mvp, false) then 4 else 0 end
     - case when coalesce(s.vaya_dia, false) then 4 else 0 end
     + case when coalesce(s.dandy, false) then 2 else 0 end
     + case when a.goalkeeper and m.goals_against = 0 then 2
            when m.goals_against > 3 then case when a.goalkeeper then -2 else -1 end
            else 0 end
     + 15 * coalesce(r.bicycle_goals, 0)
     + case when a.goalkeeper then 3 * g.n
            when g.n >= 3 then 6 + 1.5 * (g.n - 3)
            when g.n = 2 then 3.5
            when g.n = 1 then case when r.pen_scored >= 1 then 1 else 1.5 end
            else 0 end
     + 0.2 * coalesce(r.assists, 0)
     + 5 * coalesce(r.pen_saved, 0)
     - case when r.red_card and r.red_reason = 'hablar' then 10
            when r.red_card then 7
            when r.yellow_cards >= 2 then 5
            when r.yellow_cards = 1 then case when r.yellow_talk = 1 then 2 else 1 end
            else 0 end)::numeric(10,2),
    s.avg_score
  from public.matches m
  join public.attendance a on a.match_id = m.id and a.role = 'played'
  left join public.stat_rows() s on s.match_id = m.id and s.target_id = a.player_id
                                and public.results_visible(m.id)
  left join public.match_reports r on r.match_id = m.id and r.player_id = a.player_id
  cross join lateral (select coalesce(r.goals - r.bicycle_goals, 0) as n) g
  where m.published and m.finished
    and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  select p.id, m.id, m.jornada::int, m.played_on, (-3)::numeric(10,2), null::numeric
  from public.matches m
  join public.players p on p.active and p.profile_completed and p.user_id is not null and not p.pending
                       and p.created_at::date <= m.played_on
  where m.published and m.finished
    and (p_year is null or extract(year from m.played_on) = p_year)
    and exists (select 1 from public.attendance x where x.match_id = m.id and x.role = 'played')
    and not exists (select 1 from public.attendance x where x.match_id = m.id and x.player_id = p.id)
    and m.coach_player_id is distinct from p.id
    and not exists (select 1 from public.match_signups ms
                     where ms.match_id = m.id and ms.player_id = p.id and ms.signup_role = 'spectator')
$$;
revoke execute on function public.market_moves(int) from public, anon, authenticated;

insert into public.player_trophies (player_id, trophy_key, seen)
select distinct a.player_id, 'capucha_al_bus', false
  from public.matches m
  join public.attendance a on a.match_id = m.id and a.role = 'played'
 where m.published and m.finished
   and exists (select 1 from public.trophy_status(a.player_id, extract(year from m.played_on)::int) ts
                where ts.key = 'capucha_al_bus' and ts.ok)
on conflict (player_id, trophy_key) do nothing;
