-- Resultados en vivo: instantáneas agregadas cada 3 recibos, visibles solo para quien ya votó.
-- ratings no guarda orden ni autor: no se puede "cortar" en N votos; por eso la instantánea se
-- toma en el momento en que el nº de recibos llega a un múltiplo de anon_threshold() (3).

create table public.match_live_snapshots (
  match_id uuid references public.matches on delete cascade,
  ballots_count int not null check (ballots_count > 0),
  taken_at timestamptz not null default now(),
  payload jsonb not null,
  primary key (match_id, ballots_count)
);
alter table public.match_live_snapshots enable row level security;
revoke all on public.match_live_snapshots from public, anon, authenticated;

-- Las reglas de premios y resultados pasan a funciones con p_live: en vivo se omite solo la
-- condición de votación cerrada (results_visible). Las versiones de 1 argumento siguen igual.
create function public.mvp_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and (p_live or public.results_visible(m.id))
  ), rated_targets as (
    select r.match_id, r.target_id, round(avg(r.score), 2) avg_score,
           count(*) filter (where r.score = 10) tens
      from public.ratings r join visible_match vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av join visible_match vm on vm.id = av.match_id
     where av.award = 'mvp'
     group by av.match_id, av.target_id
  ), ranked as (
    select rt.match_id, rt.target_id,
           row_number() over (partition by rt.match_id
             order by mv.votes desc, rt.avg_score desc, rt.tens desc,
                      md5(rt.match_id::text || ':' || rt.target_id::text), rt.target_id) rn
      from rated_targets rt join mvp_votes mv using (match_id, target_id)
  )
  select r.match_id, r.target_id from ranked r where r.rn = 1
$$;
revoke execute on function public.mvp_winners(uuid, boolean) from public, anon, authenticated;

create or replace function public.mvp_winners(p_match uuid)
returns table (match_id uuid, target_id uuid)
language sql stable security definer set search_path = '' as $$
  select * from public.mvp_winners(p_match, false)
$$;
revoke execute on function public.mvp_winners(uuid) from public, anon, authenticated;

create function public.match_award_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and (p_live or public.results_visible(m.id))
  ), rated_targets as (
    select r.match_id, r.target_id from public.ratings r
      join visible_match vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp as materialized (
    select w.match_id, w.target_id from public.mvp_winners(p_match, p_live) w
  ), dandy_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av join visible_match vm on vm.id = av.match_id
     where av.award = 'dandy'
     group by av.match_id, av.target_id
  ), dandy_ranked as (
    select dv.match_id, dv.target_id,
           rank() over (partition by dv.match_id order by dv.votes desc) position
      from dandy_votes dv
  ), dandy as materialized (
    select d.match_id, d.target_id from dandy_ranked d
      join rated_targets rt using (match_id, target_id)
     where d.position = 1
  ), vaya_candidates as (
    select rt.match_id, rt.target_id from rated_targets rt
     where not exists (select 1 from mvp w where w.match_id = rt.match_id and w.target_id = rt.target_id)
       and not exists (select 1 from dandy w where w.match_id = rt.match_id and w.target_id = rt.target_id)
  ), vaya_votes as (
    select av.match_id, av.target_id, count(*) votes
      from public.award_votes av join vaya_candidates vc using (match_id, target_id)
     where av.award = 'vaya_dia'
     group by av.match_id, av.target_id
  ), vaya as (
    select v.match_id, v.target_id from (
      select vv.match_id, vv.target_id,
             rank() over (partition by vv.match_id order by vv.votes desc) position
        from vaya_votes vv
    ) v where v.position = 1
  )
  select m.match_id, 'mvp'::public.award, m.target_id from mvp m
  union all
  select d.match_id, 'dandy'::public.award, d.target_id from dandy d
  union all
  select v.match_id, 'vaya_dia'::public.award, v.target_id from vaya v
$$;
revoke execute on function public.match_award_winners(uuid, boolean) from public, anon, authenticated;

create or replace function public.match_award_winners(p_match uuid)
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  select * from public.match_award_winners(p_match, false)
$$;
revoke execute on function public.match_award_winners(uuid) from public, anon, authenticated;

-- Interna (sin grant): núcleo de match_results. Sin comentarios ni nota del rival.
create function public.match_results_core(p_match uuid, p_live boolean)
returns table (target_id uuid, display_name text, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, awards jsonb, badges jsonb)
language sql stable security definer set search_path = '' as $$
  with rated_targets as (
    select r.target_id, r.kind, round(avg(r.score), 2) avg_score, count(*) n_ratings
      from public.ratings r
     where r.match_id = p_match and (p_live or public.results_visible(p_match))
     group by r.target_id, r.kind
    having count(*) >= public.anon_threshold()
  ), award_counts as (
    select av.target_id, av.award, count(*) n
      from public.award_votes av
     where av.match_id = p_match
     group by av.target_id, av.award
  ), winners as materialized (
    select w.target_id, w.award from public.match_award_winners(p_match, p_live) w
  )
  select r.target_id, p.display_name, r.kind, r.avg_score, r.n_ratings,
         case when r.kind = 'player' then
           (select coalesce(jsonb_object_agg(a.award, a.n), '{}') from award_counts a
             join winners w on w.target_id = a.target_id and w.award = a.award
            where a.target_id = r.target_id)
         else '{}' end,
         (select coalesce(jsonb_object_agg(x.badge, x.n), '{}') from
            (select bk badge, count(*) n
               from public.ratings r2 cross join lateral unnest(r2.badges) bk
              where r2.match_id = p_match and r2.target_id = r.target_id and r2.kind = r.kind
              group by bk) x)
    from rated_targets r join public.players p on p.id = r.target_id
   order by r.kind, r.avg_score desc
$$;
revoke execute on function public.match_results_core(uuid, boolean) from public, anon, authenticated;

create or replace function public.match_results(p_match uuid)
returns table (target_id uuid, display_name text, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, awards jsonb, badges jsonb)
language sql stable security definer set search_path = '' as $$
  select * from public.match_results_core(p_match, false)
$$;
revoke execute on function public.match_results(uuid) from public, anon;
grant execute on function public.match_results(uuid) to authenticated;

-- submit_ballot: copia exacta de 0035 + toma de instantánea al final.
create or replace function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb, p_rival_score numeric default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches;
  v_expected uuid[];
  v_got uuid[];
  v_n int;
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;

  select * into v_m from public.matches where id = p_match;
  if not found or not v_m.published then
    raise exception 'partido no disponible';
  end if;
  if now() >= v_m.voting_closes_at then
    raise exception 'votacion cerrada';
  end if;
  if v_m.voting_opens_at is null then
    raise exception 'Un administrador debe indicar la hora de inicio del partido.';
  end if;
  if now() < v_m.voting_opens_at then
    raise exception 'La votación se abre una hora después del inicio del partido.';
  end if;
  if not exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'no asististe al partido';
  end if;
  if jsonb_typeof(p_ratings) is distinct from 'array' or jsonb_typeof(p_awards) is distinct from 'object' then
    raise exception 'formato invalido';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where e->>'kind' is null or e->>'kind' not in ('player', 'coach')) then
    raise exception 'kind invalido';
  end if;

  -- Jugadores: exactamente los 'played' menos yo, una vez cada uno (lesionados no puntuables).
  select coalesce(array_agg(player_id order by player_id), '{}') into v_expected
    from public.attendance where match_id = p_match and role = 'played' and player_id <> v_me;
  select coalesce(array_agg((e->>'target_id')::uuid order by (e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'player';
  if v_got is distinct from v_expected then
    raise exception 'debes puntuar una vez a cada jugador que jugo, sin incluirte';
  end if;

  -- DT: obligatorio si existe y no soy yo.
  select coalesce(array_agg((e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'coach';
  if v_got is distinct from (case when v_m.coach_player_id is null or v_m.coach_player_id = v_me
                                  then '{}'::uuid[] else array[v_m.coach_player_id] end) then
    raise exception 'puntuacion de DT invalida';
  end if;

  -- Nota sobre el valor original (antes del redondeo de numeric(3,1)): -2..10 en pasos de 0.5.
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where jsonb_typeof(e->'score') is distinct from 'number'
                or (e->>'score')::numeric not between -2 and 10
                or mod((e->>'score')::numeric * 2, 1) <> 0) then
    raise exception 'nota invalida: -2 a 10 en pasos de 0.5';
  end if;

  -- Nota opcional al rival: 0..10 en pasos de 0.5.
  if p_rival_score is not null and (p_rival_score not between 0 and 10 or mod(p_rival_score * 2, 1) <> 0) then
    raise exception 'nota de rival invalida: 0 a 10 en pasos de 0.5';
  end if;

  -- Premios: los tres, cada uno a un jugador que jugo (no a uno mismo).
  if (select count(*) from jsonb_object_keys(p_awards)) <> 3
     or not (p_awards ?& array['mvp', 'dandy', 'vaya_dia']) then
    raise exception 'premios invalidos: mvp, dandy y vaya_dia';
  end if;
  if exists (select 1 from jsonb_each_text(p_awards) a
             where a.value::uuid = v_me
                or not exists (select 1 from public.attendance t
                               where t.match_id = p_match and t.role = 'played' and t.player_id = a.value::uuid)) then
    raise exception 'premio a un jugador no valido';
  end if;

  -- Chapas: array "badges" (<= 3, sin repetir, claves existentes: lo valida el trigger) o, por
  -- compatibilidad con la app antigua, pos_badge/neg_badge con su tipo.
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where e ? 'badges' and case when jsonb_typeof(e->'badges') is distinct from 'array' then true
                else exists (select 1 from jsonb_array_elements(e->'badges') b where jsonb_typeof(b) <> 'string') end) then
    raise exception 'formato invalido';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where e ? 'badges' and jsonb_array_length(e->'badges') > 3) then
    raise exception 'máximo 3 chapas';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where not e ? 'badges' and e->>'pos_badge' is not null
               and (select kind from public.badges where key = e->>'pos_badge') is distinct from 'positive') then
    raise exception 'pos_badge debe ser positiva';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where not e ? 'badges' and e->>'neg_badge' is not null
               and (select kind from public.badges where key = e->>'neg_badge') is distinct from 'negative') then
    raise exception 'neg_badge debe ser negativa';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador.
  begin
    insert into public.ballots (match_id, voter_id) values (p_match, v_me);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;

  -- DT sin chapas, maximo 3, sin duplicados y comentario <=280 los valida la tabla/trigger.
  insert into public.ratings (match_id, target_id, kind, score, comment, badges)
  select p_match, (e->>'target_id')::uuid, (e->>'kind')::public.rating_kind, (e->>'score')::numeric,
         nullif(btrim(e->>'comment'), ''),
         case when e ? 'badges' then array(select jsonb_array_elements_text(e->'badges'))
              else array_remove(array[e->>'pos_badge', e->>'neg_badge'], null) end
    from jsonb_array_elements(p_ratings) e;

  insert into public.award_votes (match_id, award, target_id)
  select p_match, a.key::public.award, a.value::uuid from jsonb_each_text(p_awards) a;

  -- Recuento de dieces para Chupapollas (group by: el DT que también juega sale dos veces).
  -- Solo votante, destinatario y n (tope 3): sin partido, fecha, otras notas ni comentarios.
  insert into private.ten_counts (voter_id, target_id, n)
  select v_me, (e->>'target_id')::uuid, least(count(*), 3)
    from jsonb_array_elements(p_ratings) e
   where (e->>'score')::numeric = 10
   group by 2
  on conflict (voter_id, target_id) do update set n = least(private.ten_counts.n + excluded.n, 3);

  -- Solo dos acumulados hasta 10. Se registran en la misma transacción que la papeleta.
  insert into private.rajador_counts as c (voter_id, negative_count, low_count)
  select v_me, least(count(*) filter (where score < 0), 10),
         least(count(*) filter (where score between 0 and 3), 10)
    from (select (e->>'score')::numeric as score from jsonb_array_elements(p_ratings) e) scores
  having count(*) filter (where score <= 3) > 0
  on conflict (voter_id) do update
     set negative_count = least(c.negative_count + excluded.negative_count, 10),
         low_count = least(c.low_count + excluded.low_count, 10)
   where (c.negative_count < 10 and excluded.negative_count > 0)
      or (c.low_count < 10 and excluded.low_count > 0);

  -- Sin autor ni fecha ni vinculo con el recibo (igual que ratings).
  if p_rival_score is not null then
    insert into public.rival_ratings (match_id, score) values (p_match, p_rival_score);
  end if;

  -- Instantánea en vivo cada anon_threshold() recibos. El bloqueo del partido serializa votos
  -- concurrentes para que cada uno cuente los recibos ya confirmados y no se salte un múltiplo.
  perform 1 from public.matches where id = p_match for update;
  select count(*) into v_n from public.ballots where match_id = p_match;
  if v_n >= public.anon_threshold() and v_n % public.anon_threshold() = 0 then
    insert into public.match_live_snapshots (match_id, ballots_count, payload)
    -- Payload reducido: comparando dos instantáneas, un n_ratings que sube 2 (no 3) delata que el
    -- objetivo votó en ese grupo, y medias/recuentos exactos permitirían despejar una nota concreta.
    -- Por eso: sin n_ratings, media redondeada a 0,5, premios solo como ganador provisional y chapas
    -- como presencia (las 3 más repetidas, sin cifra). Se mantiene el umbral por objetivo.
    select p_match, v_n, coalesce(jsonb_agg(jsonb_build_object(
             'target_id', r.target_id, 'display_name', r.display_name, 'kind', r.kind,
             'avg_score', round(r.avg_score * 2) / 2,
             'awards', (select coalesce(jsonb_object_agg(k, 0), '{}') from jsonb_object_keys(r.awards) k),
             'badges', (select coalesce(jsonb_object_agg(b.key, 0), '{}') from
                          (select e.key from jsonb_each(r.badges) e order by e.value::int desc, e.key limit 3) b))), '[]')
      from public.match_results_core(p_match, true) r
    on conflict (match_id, ballots_count) do nothing;
  end if;
end $$;

revoke execute on function public.submit_ballot(uuid, jsonb, jsonb, numeric) from public, anon, authenticated;
grant execute on function public.submit_ballot(uuid, jsonb, jsonb, numeric) to authenticated;

-- Resultados provisionales: solo miembros con recibo en el partido. Nunca el nº real de recibos.
create function public.match_live_results(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_s public.match_live_snapshots;
begin
  if v_me is null or not public.is_member()
     or not exists (select 1 from public.matches m where m.id = p_match and m.published) then
    return null;
  end if;
  if not exists (select 1 from public.ballots b where b.match_id = p_match and b.voter_id = v_me) then
    return jsonb_build_object('state', 'needs_vote');
  end if;
  if exists (select 1 from public.matches m where m.id = p_match and now() >= m.voting_closes_at) then
    return jsonb_build_object('state', 'final');
  end if;
  select * into v_s from public.match_live_snapshots s
   where s.match_id = p_match order by s.ballots_count desc limit 1;
  if not found then
    return jsonb_build_object('state', 'waiting', 'needed', public.anon_threshold());
  end if;
  return jsonb_build_object('state', 'live', 'published_ballots', v_s.ballots_count,
                            'results', v_s.payload);
end $$;
revoke execute on function public.match_live_results(uuid) from public, anon, authenticated;
grant execute on function public.match_live_results(uuid) to authenticated;
