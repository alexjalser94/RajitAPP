-- RajitAPP 0020: hasta 3 chapas por valoracion, de cualquier tipo (positivas y/o negativas), sin repetir.
-- ratings.badges text[] sustituye a pos_badge/neg_badge. Las columnas antiguas se conservan (obsoletas,
-- sin uso) para que una app antigua no rompa durante el despliegue: submit_ballot las sigue aceptando
-- en la entrada y las convierte a badges. Sin autor ni fecha: ratings no cambia en anonimato.
-- create or replace conserva los permisos (grants/revokes) de cada funcion.

alter table public.ratings add column badges text[] not null default '{}';
comment on column public.ratings.pos_badge is 'OBSOLETA (0020): usar badges';
comment on column public.ratings.neg_badge is 'OBSOLETA (0020): usar badges';

create or replace function public.ratings_check_badges() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.kind = 'coach' and (new.pos_badge is not null or new.neg_badge is not null or cardinality(new.badges) > 0) then
    raise exception 'el DT no lleva insignias';
  end if;
  if new.pos_badge is not null and
     (select kind from public.badges where key = new.pos_badge) is distinct from 'positive' then
    raise exception 'pos_badge debe ser positiva';
  end if;
  if new.neg_badge is not null and
     (select kind from public.badges where key = new.neg_badge) is distinct from 'negative' then
    raise exception 'neg_badge debe ser negativa';
  end if;
  if cardinality(new.badges) > 3 then
    raise exception 'máximo 3 chapas';
  end if;
  if exists (select 1 from unnest(new.badges) k where not exists (select 1 from public.badges b where b.key = k)) then
    raise exception 'chapa inexistente';
  end if;
  if (select count(distinct k) from unnest(new.badges) k) <> cardinality(new.badges) then
    raise exception 'chapas repetidas';
  end if;
  return new;
end $$;

-- Backfill: las chapas antiguas pasan al array (orden: positiva, negativa).
update public.ratings set badges = array_remove(array[pos_badge, neg_badge], null)
 where pos_badge is not null or neg_badge is not null;

create or replace function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb, p_rival_score numeric default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches;
  v_expected uuid[];
  v_got uuid[];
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

  -- Sin autor ni fecha ni vinculo con el recibo (igual que ratings).
  if p_rival_score is not null then
    insert into public.rival_ratings (match_id, score) values (p_match, p_rival_score);
  end if;
end $$;

-- Lecturas: mismas firmas, salidas y umbrales; solo cambia de donde salen las chapas.
create or replace function public.match_results(p_match uuid)
returns table (target_id uuid, display_name text, kind public.rating_kind, avg_score numeric,
               n_ratings bigint, awards jsonb, badges jsonb)
language sql stable security definer set search_path = '' as $$
  select r.target_id, p.display_name, r.kind, round(avg(r.score), 2), count(*),
         case when r.kind = 'player' then
           (select coalesce(jsonb_object_agg(a.award, a.n), '{}') from
              (select av.award, count(*) n from public.award_votes av
                where av.match_id = p_match and av.target_id = r.target_id group by av.award) a)
         else '{}' end,
         (select coalesce(jsonb_object_agg(x.badge, x.n), '{}') from
            (select bk badge, count(*) n
               from public.ratings r2 cross join lateral unnest(r2.badges) bk
              where r2.match_id = p_match and r2.target_id = r.target_id and r2.kind = r.kind
              group by bk) x)
    from public.ratings r join public.players p on p.id = r.target_id
   where r.match_id = p_match and public.results_visible(p_match)
   group by r.target_id, p.display_name, r.kind
  -- Objetivo con < k ratings: fila entera suprimida (media, insignias y premios).
  having count(*) >= public.anon_threshold()
   order by r.kind, 4 desc
$$;

-- pos_badges/neg_badges = numero de chapas positivas/negativas recibidas (segun su tipo actual).
create or replace function public.stat_rows()
returns table (match_id uuid, played_on date, opponent text, target_id uuid, avg_score numeric,
               mvp boolean, dandy boolean, vaya_dia boolean, pos_badges bigint, neg_badges bigint)
language sql stable security definer set search_path = '' as $$
  with vm as (
    select m.id, m.played_on, m.opponent from public.matches m where public.results_visible(m.id)
  ), rr as (
    select vm.id match_id, vm.played_on, vm.opponent, r.target_id, round(avg(r.score), 2) avg_score,
           coalesce(sum(bc.pos), 0)::bigint pos_badges, coalesce(sum(bc.neg), 0)::bigint neg_badges
      from vm join public.ratings r on r.match_id = vm.id and r.kind = 'player'
      cross join lateral (select count(*) filter (where b.kind = 'positive') pos,
                                 count(*) filter (where b.kind = 'negative') neg
                            from unnest(r.badges) k join public.badges b on b.key = k) bc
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

-- Resumen personal (null si no eres miembro). Solo agregados de stat_rows().
create or replace function public.season_wrapped(p_year int, p_player uuid default public.me()) returns jsonb
language sql stable security definer set search_path = '' as $$
  with s as (
    select * from public.stat_rows() where target_id = p_player and extract(year from played_on) = p_year
  ), rk as (
    select r.player_id, rank() over (order by r.avg_score desc) pos
      from public.season_rankings(p_year) r where r.avg_score is not null
  ), bd as (
    select b.key, b.label, b.emoji, count(*) n
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
      cross join lateral unnest(r.badges) k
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
create or replace function public.match_summary(p_match uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  with s as (
    select s.*, p.display_name from public.stat_rows() s join public.players p on p.id = s.target_id
     where s.match_id = p_match
  ), bd as (
    select b.key, b.label, b.emoji, count(*) n
      from s join public.ratings r on r.match_id = p_match and r.target_id = s.target_id and r.kind = 'player'
      cross join lateral unnest(r.badges) k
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
    ), rr as (
      select r.score, r.comment, r.badges
        from public.ratings r join vis on vis.match_id = r.match_id
       where r.target_id = p_player and r.kind = 'player'
    ), bd as (
      select b.label, b.emoji, b.kind, count(*) n
        from rr cross join lateral unnest(rr.badges) bk
        join public.badges b on b.key = bk
       group by b.label, b.emoji, b.kind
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
      'comments', (select coalesce(jsonb_agg(c.t order by random()), '[]')
                     from (select btrim(comment) t from rr where nullif(btrim(comment), '') is not null) c))
  );
end $$;
