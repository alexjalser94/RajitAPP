-- RajitAPP 0004: estadisticas, votacion del mes, wrapped y resumen de partido.
-- Anonimato: todo sale de stat_rows(), que solo usa partidos con results_visible() y, por jugador,
-- filas con >= anon_threshold() ratings (mismo criterio que match_results). Nunca votos individuales.

-- Interna (sin grant): una fila por (partido visible, jugador puntuado con >= k ratings).
-- Ganador de premio = mas votos en ese partido (empates: todos ganan).
-- ponytail: recalcula todos los partidos visibles en cada llamada; materializar si crece mucho.
create function public.stat_rows()
returns table (match_id uuid, played_on date, opponent text, target_id uuid, avg_score numeric,
               mvp boolean, dandy boolean, vaya_dia boolean, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with vm as (
    select m.id, m.played_on, m.opponent from public.matches m where public.results_visible(m.id)
  ), rr as (
    select vm.id match_id, vm.played_on, vm.opponent, r.target_id, round(avg(r.score), 2) avg_score,
           count(r.pos_badge) pos_badges, count(r.neg_badge) neg_badges
      from vm join public.ratings r on r.match_id = vm.id and r.kind = 'player'
     group by vm.id, vm.played_on, vm.opponent, r.target_id
    having count(*) >= public.anon_threshold()
  ), aw as (
    select av.match_id, av.award, av.target_id,
           rank() over (partition by av.match_id, av.award order by count(*) desc) rk
      from public.award_votes av join vm on vm.id = av.match_id
     group by av.match_id, av.award, av.target_id
  )
  select rr.match_id, rr.played_on, rr.opponent, rr.target_id, rr.avg_score,
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'mvp' and aw.rk = 1),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'dandy' and aw.rk = 1),
         exists (select 1 from aw where aw.match_id = rr.match_id and aw.target_id = rr.target_id and aw.award = 'vaya_dia' and aw.rk = 1),
         rr.pos_badges, rr.neg_badges
    from rr
$$;

-- Partidos jugados (asistencia 'played' en partidos publicados): no es dato de voto.
create function public.season_rankings(p_year int)
returns table (player_id uuid, display_name text, avatar_path text, played bigint, rated bigint,
               avg_score numeric, mvp bigint, dandy bigint, vaya_dia bigint, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.stat_rows() where extract(year from played_on) = p_year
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

-- Top 3 por media de sus 3 mejores partidos del mes (minimo 2 partidos puntuados).
create function public.month_candidates(p_month date)
returns table (player_id uuid, display_name text, avatar_path text, avg_top3 numeric, n_matches bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select target_id, avg_score,
           row_number() over (partition by target_id order by avg_score desc) rn,
           count(*) over (partition by target_id) n
      from public.stat_rows()
     where played_on >= date_trunc('month', p_month)::date
       and played_on < (date_trunc('month', p_month) + interval '1 month')::date
  )
  select p.id, p.display_name, p.avatar_path, round(avg(s.avg_score), 2), max(s.n)
    from s join public.players p on p.id = s.target_id
   where s.rn <= 3 and s.n >= 2
   group by p.id, p.display_name, p.avatar_path
   order by 4 desc, 2, 1
   limit 3
$$;

create function public.open_month_poll(p_month date, p_closes_at timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'solo administradores' using errcode = '42501'; end if;
  if p_month is null or extract(day from p_month) <> 1 then raise exception 'mes invalido'; end if;
  if p_closes_at is null or p_closes_at <= now() then raise exception 'el cierre debe ser futuro'; end if;
  insert into public.month_polls (month, closes_at) values (p_month, p_closes_at)
  on conflict (month) do update set closes_at = excluded.closes_at;
end $$;

create function public.submit_month_vote(p_month date, p_target uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_closes timestamptz;
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;
  select closes_at into v_closes from public.month_polls where month = p_month;
  if not found then raise exception 'no hay votacion para ese mes'; end if;
  if now() >= v_closes then raise exception 'votacion cerrada'; end if;
  if not exists (select 1 from public.attendance a join public.matches m on m.id = a.match_id
                  where a.player_id = v_me and m.published
                    and m.played_on >= p_month and m.played_on < (p_month + interval '1 month')::date) then
    raise exception 'no asististe a ningun partido del mes';
  end if;
  if p_target is null or p_target = v_me then raise exception 'no puedes votarte'; end if;
  if not exists (select 1 from public.month_candidates(p_month) c where c.player_id = p_target) then
    raise exception 'candidato no valido';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador.
  begin
    insert into public.month_ballots (month, voter_id) values (p_month, v_me);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;
  insert into public.month_votes (month, target_id) values (p_month, p_target);
end $$;

-- Solo con votacion cerrada y >= k recibos (si no, vacio).
create function public.month_results(p_month date)
returns table (player_id uuid, display_name text, votes bigint)
language sql stable security definer set search_path = '' as $$
  select p.id, p.display_name, count(*)
    from public.month_votes v join public.players p on p.id = v.target_id
   where v.month = p_month and public.is_member()
     and exists (select 1 from public.month_polls mp where mp.month = p_month and now() >= mp.closes_at)
     and (select count(*) from public.month_ballots b where b.month = p_month) >= public.anon_threshold()
   group by p.id, p.display_name
   order by 3 desc, 2
$$;

-- Resumen personal (null si no eres miembro). Solo agregados de stat_rows().
create function public.season_wrapped(p_year int, p_player uuid default public.me()) returns jsonb
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.stat_rows() where target_id = p_player and extract(year from played_on) = p_year
  ), rk as (
    select r.player_id, rank() over (order by r.avg_score desc) pos
      from public.season_rankings(p_year) r where r.avg_score is not null
  ), bd as (
    select b.key, b.label, b.emoji, count(*) n
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
      cross join lateral unnest(array[r.pos_badge, r.neg_badge]) k
      join public.badges b on b.key = k
     group by b.key, b.label, b.emoji
     order by n desc, b.key
     limit 3
  )
  select case when public.is_member() then jsonb_build_object(
    'year', p_year,
    'display_name', (select display_name from public.players where id = p_player),
    'played', (select count(*) from public.attendance a join public.matches m on m.id = a.match_id
                where a.player_id = p_player and a.role = 'played' and m.published
                  and extract(year from m.played_on) = p_year),
    'rated', (select count(*) from s),
    'avg_score', (select round(avg(avg_score), 2) from s),
    'best', (select jsonb_build_object('played_on', played_on, 'opponent', opponent, 'score', avg_score)
               from s order by avg_score desc, played_on limit 1),
    'worst', (select jsonb_build_object('played_on', played_on, 'opponent', opponent, 'score', avg_score)
                from s order by avg_score, played_on limit 1),
    'badges', (select coalesce(jsonb_agg(jsonb_build_object('key', key, 'label', label, 'emoji', emoji, 'n', n)), '[]') from bd),
    'awards', (select jsonb_build_object('mvp', count(*) filter (where mvp), 'dandy', count(*) filter (where dandy),
                                         'vaya_dia', count(*) filter (where vaya_dia)) from s),
    'rank', (select pos from rk where player_id = p_player),
    'ranked', (select count(*) from rk)
  ) end
$$;

-- Resumen compartible; null si los resultados no son visibles.
create function public.match_summary(p_match uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  with s as (
    select s.*, p.display_name from public.stat_rows() s join public.players p on p.id = s.target_id
     where s.match_id = p_match
  ), bd as (
    select b.key, b.label, b.emoji, count(*) n
      from s join public.ratings r on r.match_id = p_match and r.target_id = s.target_id and r.kind = 'player'
      cross join lateral unnest(array[r.pos_badge, r.neg_badge]) k
      join public.badges b on b.key = k
     group by b.key, b.label, b.emoji
     order by n desc, b.key
     limit 1
  )
  select jsonb_build_object(
    'played_on', m.played_on, 'opponent', m.opponent, 'goals_for', m.goals_for, 'goals_against', m.goals_against,
    'mvp', (select coalesce(jsonb_agg(display_name), '[]') from s where mvp),
    'dandy', (select coalesce(jsonb_agg(display_name), '[]') from s where dandy),
    'vaya_dia', (select coalesce(jsonb_agg(display_name), '[]') from s where vaya_dia),
    'best', (select jsonb_build_object('name', display_name, 'score', avg_score) from s order by avg_score desc, display_name limit 1),
    'worst', (select jsonb_build_object('name', display_name, 'score', avg_score) from s order by avg_score, display_name limit 1),
    'top_badge', (select jsonb_build_object('key', key, 'label', label, 'emoji', emoji, 'n', n) from bd))
    from public.matches m
   where m.id = p_match and public.results_visible(p_match)
$$;

revoke execute on function
  public.stat_rows(),
  public.season_rankings(int),
  public.month_candidates(date),
  public.open_month_poll(date, timestamptz),
  public.submit_month_vote(date, uuid),
  public.month_results(date),
  public.season_wrapped(int, uuid),
  public.match_summary(uuid)
from public, anon, authenticated;
grant execute on function
  public.season_rankings(int),
  public.month_candidates(date),
  public.open_month_poll(date, timestamptz),
  public.submit_month_vote(date, uuid),
  public.month_results(date),
  public.season_wrapped(int, uuid),
  public.match_summary(uuid)
to authenticated;
