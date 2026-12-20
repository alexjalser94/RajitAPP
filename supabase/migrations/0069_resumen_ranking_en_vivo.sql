-- 0069: EXCEPCIÓN DECIDIDA POR EL DUEÑO. Resumen, clasificación y comentarios en vivo.
-- Con la votación ABIERTA, un partido publicado con >= anon_threshold() recibos se muestra SOLO a
-- quien ya tiene recibo de ese partido (live_summary_visible):
--   * match_wrapped / matches_with_summary (resumen) y season_rankings_live (clasificación):
--     por objetivo >= k valoraciones; premios provisionales (match_award_winners(p, true))
--     restringidos a objetivos con >= k valoraciones.
--   * match_comments / player_feedback ("Lo que dicen de ti"): por objetivo >= k valoraciones y
--     >= k comentarios no vacíos. Se leen siempre en directo de ratings (nunca instantáneas).
-- Sin autor, sin nº de recibos. match_live_snapshots no cambia de semántica.
-- Trofeos, Wrapped de temporada, mercado, jugador del mes y estadísticas finales siguen con
-- stat_rows() / season_rankings (votación cerrada, k = 3): no se tocan.
-- CONSECUENCIA ACEPTADA: quien ya votó ve medias, premios y comentarios antes del cierre y sabe que
-- el partido alcanzó 3 recibos; entre refrescos, un comentario o un cambio de media aparece justo
-- cuando vota alguien, lo que acota el voto del último votante (igual que el en vivo de 0056).

-- Interna (sin grant): partido abierto con >= k recibos y recibo propio.
create function public.live_summary_visible(p_match uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_member() and exists (
    select 1 from public.matches m
     where m.id = p_match and m.published and now() < m.voting_closes_at
       and exists (select 1 from public.ballots b where b.match_id = m.id and b.voter_id = public.me())
       and (select count(*) from public.ballots b where b.match_id = m.id) >= public.anon_threshold())
$$;
revoke execute on function public.live_summary_visible(uuid) from public, anon, authenticated;

-- match_wrapped (misma firma): final como 0049; en vivo con la regla de arriba y 'live': true.
create or replace function public.match_wrapped(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_m public.matches;
  v_live boolean;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into v_m from public.matches m where m.id = p_match and m.published;
  if not found then return null; end if;
  if v_m.finished and public.results_visible(p_match) then v_live := false;
  elsif public.live_summary_visible(p_match) then v_live := true;
  else return null;
  end if;

  return jsonb_build_object(
    'live', v_live,
    'match', jsonb_build_object('jornada', v_m.jornada, 'played_on', v_m.played_on, 'opponent', v_m.opponent,
                                'goals_for', v_m.goals_for, 'goals_against', v_m.goals_against, 'finished', v_m.finished),
    'awards', (
      with rated as (
        select r.target_id from public.match_results_core(p_match, v_live) r
         where r.kind = 'player' and r.n_ratings >= public.anon_threshold()
      )
      select jsonb_build_object(
        'mvp', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'mvp'), '[]'),
        'vaya_dia', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'vaya_dia'), '[]'),
        'dandy', coalesce(jsonb_agg(jsonb_build_object('player_id', p.id, 'name', p.display_name)) filter (where w.award = 'dandy'), '[]'))
      from public.match_award_winners(p_match, v_live) w
      join rated on rated.target_id = w.target_id
      join public.players p on p.id = w.target_id),
    'players', (
      with res as (
        select r.target_id, r.avg_score, r.n_ratings, r.badges
          from public.match_results_core(p_match, v_live) r
         where r.kind = 'player' and r.n_ratings >= public.anon_threshold()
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

-- matches_with_summary (misma firma): + partidos abiertos visibles en vivo para el consultante.
create or replace function public.matches_with_summary() returns setof uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query select m.id from public.matches m
    where m.published and ((m.finished and public.results_visible(m.id)) or public.live_summary_visible(m.id));
end $$;
revoke all on function public.matches_with_summary() from public, anon, authenticated;
grant execute on function public.matches_with_summary() to authenticated;

-- Interna (sin grant): stat_rows() + partidos en vivo visibles para el consultante (k por objetivo).
create function public.live_stat_rows()
returns table (match_id uuid, played_on date, opponent text, target_id uuid, avg_score numeric,
               mvp boolean, dandy boolean, vaya_dia boolean, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  select * from public.stat_rows()
  union all
  select m.id, m.played_on, m.opponent, r.target_id, r.avg_score,
         exists (select 1 from public.match_award_winners(m.id, true) w where w.target_id = r.target_id and w.award = 'mvp'),
         exists (select 1 from public.match_award_winners(m.id, true) w where w.target_id = r.target_id and w.award = 'dandy'),
         exists (select 1 from public.match_award_winners(m.id, true) w where w.target_id = r.target_id and w.award = 'vaya_dia'),
         (select coalesce(sum(e.value::int), 0) from jsonb_each_text(r.badges) e
            join public.badges b on b.key = e.key and b.kind = 'positive')::bigint,
         (select coalesce(sum(e.value::int), 0) from jsonb_each_text(r.badges) e
            join public.badges b on b.key = e.key and b.kind = 'negative')::bigint
    from public.matches m
    cross join lateral public.match_results_core(m.id, true) r
   where m.published and now() < m.voting_closes_at and public.live_summary_visible(m.id)
     and r.kind = 'player' and r.n_ratings >= public.anon_threshold()
$$;
revoke execute on function public.live_stat_rows() from public, anon, authenticated;

-- Clasificación con los partidos en vivo del consultante. Misma salida que season_rankings, que no
-- cambia (la usa season_wrapped).
create function public.season_rankings_live(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.live_stat_rows() where extract(year from played_on) = p_year
  ), pl as (
    select a.player_id, count(*) n
      from public.attendance a join public.matches m on m.id = a.match_id
     where a.role = 'played' and m.published and extract(year from m.played_on) = p_year
     group by a.player_id
  )
  select p.id, p.display_name, p.avatar_path, coalesce(pl.n, 0),
         count(s.match_id), round(avg(s.avg_score), 2),
         count(*) filter (where s.mvp), count(*) filter (where s.dandy), count(*) filter (where s.vaya_dia),
         coalesce(sum(s.pos_badges), 0)::bigint, coalesce(sum(s.neg_badges), 0)::bigint
    from public.players p
    left join pl on pl.player_id = p.id
    left join s on s.target_id = p.id
   where public.is_member() and (pl.n is not null or s.match_id is not null)
   group by p.id, p.display_name, p.avatar_path, pl.n
   order by 6 desc nulls last, 2
$$;
revoke execute on function public.season_rankings_live(int) from public, anon, authenticated;
grant execute on function public.season_rankings_live(int) to authenticated;

-- Interna (sin grant): comentarios de un objetivo visibles en vivo (>= k valoraciones y >= k comentarios).
create function public.live_comments_visible(p_match uuid, p_target uuid, p_kind public.rating_kind) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.live_summary_visible(p_match) and exists (
    select 1 from public.ratings r
     where r.match_id = p_match and r.target_id = p_target and r.kind = p_kind
    having count(*) >= public.anon_threshold()
       and count(*) filter (where nullif(btrim(r.comment), '') is not null) >= public.anon_threshold())
$$;
revoke execute on function public.live_comments_visible(uuid, uuid, public.rating_kind) from public, anon, authenticated;

-- match_comments (misma firma, = 0003) + en vivo.
create or replace function public.match_comments(p_match uuid)
returns table (target text, comment text)
language sql volatile security definer set search_path = '' as $$
  select p.display_name, r.comment
    from public.ratings r join public.players p on p.id = r.target_id
   where r.match_id = p_match and r.comment is not null
     and ((public.results_visible(p_match)
           and (select count(*) from public.ratings r3
                 where r3.match_id = p_match and r3.target_id = r.target_id and r3.kind = r.kind)
               >= public.anon_threshold())
          or public.live_comments_visible(p_match, r.target_id, r.kind))
   order by p.display_name, random()
$$;

-- player_feedback (misma firma, = 0067) + partidos en vivo con comentarios visibles.
create or replace function public.player_feedback(p_player uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  return (
    with vis as (
      select r.match_id from public.ratings r
       where r.target_id = p_player and r.kind = 'player' and public.results_visible(r.match_id)
       group by r.match_id
      having count(*) >= public.anon_threshold()
      union
      select m.id from public.matches m
       where m.published and now() < m.voting_closes_at
         and public.live_comments_visible(m.id, p_player, 'player')
    ), rr as (
      select r.score, r.comment, r.badges
        from public.ratings r join vis on vis.match_id = r.match_id
       where r.target_id = p_player and r.kind = 'player'
    ), bd as (
      select b.key, b.label, b.emoji, b.kind, count(*) n
        from rr cross join lateral unnest(rr.badges) bk
        join public.badges b on b.key = bk
       group by b.key, b.label, b.emoji, b.kind
    )
    select jsonb_build_object(
      'n_matches', (select count(*) from vis),
      'n_ratings', (select count(*) from rr),
      'avg_score', (select round(avg(score), 2) from rr),
      'n_comments', (select count(*) from rr where nullif(btrim(comment), '') is not null),
      'top_positive', (select coalesce(jsonb_agg(jsonb_build_object('label', x.label, 'emoji', x.emoji, 'n', x.n)
                                       order by x.n desc, x.label), '[]')
                         from (select * from bd where kind = 'positive' order by n desc, label limit 3) x),
      'top_negative', (select coalesce(jsonb_agg(jsonb_build_object('label', x.label, 'emoji', x.emoji, 'n', x.n)
                                       order by x.n desc, x.label), '[]')
                         from (select * from bd where kind = 'negative' order by n desc, label limit 3) x),
      'badges', (select coalesce(jsonb_agg(jsonb_build_object('key', x.key, 'label', x.label, 'emoji', x.emoji,
                                                              'kind', x.kind, 'n', x.n)
                                           order by x.n desc, x.label), '[]') from bd x),
      'comments', (select coalesce(jsonb_agg(c.t order by random()), '[]')
                     from (select btrim(comment) t from rr where nullif(btrim(comment), '') is not null) c))
  );
end $$;
