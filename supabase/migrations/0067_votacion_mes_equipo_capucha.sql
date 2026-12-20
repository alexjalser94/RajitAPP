-- 0067: comentarios <= 250, chapa Tortuga, trofeo Capucha y al bus, Trozo del mes, estado de
-- votación para el admin, valoración del propio equipo y recuento de cada chapa en player_feedback.
-- Anonimato: team_ratings sin autor ni fecha (como rival_ratings); month_votes sigue sin autor;
-- match_vote_status solo devuelve dos números.

-- 1. Comentarios <= 250 caracteres. NOT VALID: no se tocan los ya guardados (>250 siguen visibles),
--    pero todo insert/update nuevo lo cumple.
alter table public.ratings drop constraint ratings_comment_check;
alter table public.ratings add constraint ratings_comment_check check (char_length(comment) <= 250) not valid;

-- 2. Chapas.
insert into public.badges (key, label, emoji, kind) values ('tortuga', 'Tortuga', '🐢', 'negative')
on conflict (key) do nothing;
update public.badges set emoji = '🗑️' where key = 'vaya_dia_chapa';

-- 3. Trofeo Capucha y al bus.
insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable) values
  ('capucha_al_bus', 'Capucha y al bus', '🧥🚌', 'Juega un partido que se pierde por más de 5 goles de diferencia.', 70, false, true)
on conflict (key) do nothing;

-- trophy_status: = 0055 + capucha_al_bus (jugó un partido del año perdido por 6 o más).
create or replace function public.trophy_status(p_player uuid, p_year int)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with sr as (
    select * from public.stat_rows() where extract(year from played_on) = p_year
  ), s as (
    select * from sr where target_id = p_player
  ), streak as (
    select min(avg_score) over (order by played_on, match_id rows between 2 preceding and current row) mn,
           count(*) over (order by played_on, match_id rows between 2 preceding and current row) c
      from s
  ), ym as (
    select * from public.matches m where m.published and extract(year from m.played_on) = p_year
  ), pl as (
    select a.player_id, count(*) n from public.attendance a join ym on ym.id = a.match_id
     where a.role = 'played' group by a.player_id
  ), agg as (
    select target_id, count(*) rated, avg(avg_score) a, count(*) filter (where mvp) mvps
      from sr group by target_id
  ), spec as (
    select ms.player_id, count(*) n from public.match_signups ms join ym on ym.id = ms.match_id
     where ms.signup_role = 'spectator' and ms.status = 'attended' group by ms.player_id
  ), league as (
    select ym.id, row_number() over (order by ym.played_on, ym.id) rn
      from ym where ym.jornada is not null and ym.finished
  ), lp as (
    -- gaps-and-islands: partidos de liga jugados consecutivos comparten grp.
    select l.rn - row_number() over (order by l.rn) grp
      from league l join public.attendance a on a.match_id = l.id and a.player_id = p_player and a.role = 'played'
  ), rt as (
    -- Solo valoraciones de filas visibles de stat_rows (k >= umbral); se devuelven agregadas.
    select count(*) filter (where r.score < 0) neg,
           count(*) filter (where r.score = 10) tens,
           coalesce(sum((select count(*) from unnest(r.badges) k where k = 'mecha_corta')), 0) mecha
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
  ), career as (
    -- Contadores históricos solo a partir de filas visibles de stat_rows (partido cerrado y umbral k).
    select count(distinct s_all.match_id) filter (where s_all.avg_score < 5) low_matches,
           coalesce(sum(cardinality(array_positions(r.badges, 'coladero'))), 0)::bigint coladero,
           coalesce(sum(cardinality(array_positions(r.badges, 'escopeta'))), 0)::bigint escopeta,
           coalesce(sum(cardinality(array_positions(r.badges, 'desaparecido'))), 0)::bigint desaparecido,
           coalesce(sum(cardinality(array_positions(r.badges, 'salvador'))), 0)::bigint salvador,
           coalesce(sum(cardinality(array_positions(r.badges, 'manos_hierro'))), 0)::bigint manos_hierro,
           coalesce(sum(cardinality(array_positions(r.badges, 'mago'))), 0)::bigint mago,
           coalesce(sum(cardinality(array_positions(r.badges, 'fundido'))), 0)::bigint fundido,
           coalesce(sum(cardinality(array_positions(r.badges, 'mecha_corta'))), 0)::bigint mecha_corta,
           coalesce(sum(cardinality(array_positions(r.badges, 'mantequilla'))), 0)::bigint mantequilla
      from public.stat_rows() s_all
      left join public.ratings r on r.match_id = s_all.match_id and r.target_id = s_all.target_id and r.kind = 'player'
     where s_all.target_id = p_player
  ), rep as (    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.assists), 0) assists,
           count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') hablar,
           count(*) filter (where r.red_reason = 'patada') patada,
           coalesce(sum(r.pen_committed), 0) pc, coalesce(sum(r.pen_missed), 0) pm,
           coalesce(sum(r.pen_scored), 0) ps, coalesce(sum(r.pen_won), 0) pw,
           coalesce(sum(r.fk_goals), 0) fk, coalesce(sum(r.bicycle_goals), 0) bi,
           coalesce(sum(r.own_goals), 0) og,
           coalesce(sum(r.goals) filter (where a.goalkeeper), 0) gkg,
           coalesce(sum(r.goals_conceded) filter (where a.goalkeeper), 0) conc,
           -- Juan Palomo: goles sin asistencia recibida en ese partido (penaltis cuentan; propia no).
           coalesce(sum(greatest(r.goals - coalesce((select sum(x.counted) from public.match_assists x
                                                      where x.match_id = r.match_id and x.scorer_id = p_player), 0), 0)), 0) solo
      from public.match_reports r join ym on ym.id = r.match_id
      left join public.attendance a using (match_id, player_id) -- left: informes sin fila de alineación siguen contando como en 0023
     where r.player_id = p_player
  ), mx as (
    -- Asistencias que he dado por goleador: en el año y en toda la historia (partidos publicados).
    select coalesce(max(ny), 0) year_max, coalesce(max(nt), 0) all_max from (
      select sum(ma.counted) filter (where extract(year from m.played_on) = p_year) ny, sum(ma.counted) nt
        from public.match_assists ma join public.matches m on m.id = ma.match_id and m.published
       where ma.assister_id = p_player group by ma.scorer_id) q
  ), ab as (
    -- Ausencias propias en partidos terminados del año (motivo solo del propio jugador).
    -- 'sinm' (El Sinvergüenza) cuenta todas las faltas, sea cual sea el motivo o sin motivo;
    -- las de lesión y viaje suman también a 'les' y 'via'.
    select count(*) filter (where ms.absence_reason = 'lesion') les,
           count(*) filter (where ms.absence_reason = 'viaje') via,
           count(*) sinm
      from public.match_signups ms join public.matches m on m.id = ms.match_id
     where m.finished and extract(year from m.played_on) = p_year
       and ms.player_id = p_player and ms.status = 'absent'
  ), st as (
    select (select count(*) from s) rated,
           coalesce((select n from pl where player_id = p_player), 0) played,
           (select avg(avg_score) from s) avg,
           (select count(*) from s where mvp) mvps,
           (select count(*) from s where vaya_dia) vds,
           exists (select 1 from streak where c = 3 and mn >= 7) racha,
           exists (select 1 from public.stat_rows() r where r.target_id = p_player and r.avg_score < 0) rajado,
           exists (select 1 from lp group by grp having count(*) >= 5) constante,
           (select count(*) from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
             where a.role = 'played' and a.goalkeeper and ym.finished and ym.goals_against = 0) porterias0,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and a.goalkeeper and ym.finished and ym.goals_against >= 6) nirafa,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and ym.finished and ym.goals_against - ym.goals_for >= 6) capucha,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player) dt,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for > ym.goals_against) dt_w,
           (select count(*) from ym where ym.finished and ym.coach_player_id = p_player
                                      and ym.goals_for < ym.goals_against) dt_l,
           public.season_closed(p_year) closed,
           exists (select 1 from agg where target_id = p_player and rated >= 5
                     and a = (select max(a) from agg where rated >= 5)) goat,
           exists (select 1 from agg g where g.target_id = p_player and g.mvps > 0
                     and g.mvps = (select max(mvps) from agg)
                     and g.a = (select max(a) from agg where mvps = g.mvps)) elegido,
           exists (select 1 from pl where player_id = p_player and n = (select max(n) from pl)) omni,
           exists (select 1 from pl where player_id = p_player and n = (select min(n) from pl)
                     and (select min(n) from pl) < (select max(n) from pl)) quien,
           exists (select 1 from spec where player_id = p_player and n = (select max(n) from spec)) la12,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where ym.finished and a.starter and ym.coach_player_id is not null
                    group by ym.coach_player_id having count(*) >= 2) bronco,
           -- Histórico (sin año): solo se sabe si ha dado 3 dieces a una misma persona.
           exists (select 1 from private.ten_counts tc where tc.voter_id = p_player and tc.n = 3) chupa
  )
  select t.k, coalesce(t.ok, false) from st, rt, rep, ab, mx, career, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado),
    ('constante', st.constante), ('bocas', rep.hablar >= 1), ('rompepiernas', rep.patada >= 1),
    ('rey_tangana', rt.mecha >= 10),
    ('saco_boxeo', exists (select 1 from private.rajador_counts rc where rc.voter_id = p_player and rc.negative_count = 10)),
    ('diana', exists (select 1 from private.rajador_counts rc where rc.voter_id = p_player and rc.low_count = 10)),
    ('mis_amigos', st.dt >= 5), ('pep_guardiola', st.dt_w >= 3), ('juanma_miranda', st.dt_l >= 3),
    ('pitichi', rep.goals >= 15), ('pablo_alfaro', rep.reds >= 2), ('jirafa', st.porterias0 >= 3),
    ('nirafa', st.nirafa), ('metela_tu', rep.assists >= 10), ('vaya_dia_3', st.vds >= 3),
    ('goat', st.goat and st.closed), ('el_elegido', st.elegido and st.closed),
    ('omnipresente', st.omni and st.closed), ('tu_quien_eres', st.quien and st.closed),
    ('la_12', st.la12 and st.closed),
    ('torpe', rep.pc >= 1), ('metepatas', rep.pc >= 3), ('sergio_ramos', rep.pm >= 1),
    ('deja_intentarlo', rep.pm >= 3), ('nueve_mm', rep.ps >= 1), ('triple_20', rep.ps >= 3),
    ('pillo', rep.pw >= 1), ('salmonete', rep.pw >= 3), ('francotirador', rep.fk >= 1),
    ('juninho', rep.fk >= 3), ('puskas', rep.bi >= 1), ('rogerio_ceni', rep.gkg >= 1),
    ('puchimbol', rt.neg >= 5), ('amigos_bronco', st.bronco), ('t_rex', rep.conc >= 15),
    ('estatua', rep.conc >= 30), ('el_pupas', ab.les >= 5), ('willy_fog', ab.via >= 5),
    ('sinverguenza', ab.sinm >= 10),
    ('mejor_amigo', mx.year_max >= 5), ('hermanos_otra_madre', mx.all_max >= 10),
    ('juan_palomo', rep.solo >= 5), ('impecable', rt.tens >= 1), ('chupapollas', st.chupa),
    ('mala_epoca', career.low_matches >= 3),
    ('queso_suizo', career.coladero >= 30), ('punteria_feria', career.escopeta >= 30),
    ('sturridge', career.desaparecido >= 30), ('dali', career.salvador >= 30),
    ('terminator', career.manos_hierro >= 30), ('oliver_y_benji', career.mago >= 30),
    ('tieso', career.fundido >= 30), ('cerilla', career.mecha_corta >= 30),
    ('flan', career.mantequilla >= 30),
    ('mal_dia', rep.og >= 1), ('enemigo_casa', rep.og >= 3), ('capucha_al_bus', st.capucha)
  ) t(k, ok)
$$;
revoke execute on function public.trophy_status(uuid, int) from public, anon, authenticated;

-- 6. Valoración del propio equipo (sin autor ni fecha, como rival_ratings).
create table public.team_ratings (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches on delete cascade,
  score numeric(3,1) check (score between 0 and 10 and score * 2 = floor(score * 2)),
  comment text check (char_length(comment) <= 250),
  check (score is not null or comment is not null)
);
create index on public.team_ratings (match_id);
alter table public.team_ratings enable row level security;
revoke all on public.team_ratings from anon, authenticated;

drop function public.submit_ballot(uuid, jsonb, jsonb, numeric);
-- submit_ballot = 0056 + nota/comentario opcional al propio equipo (al final, con default).
create function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb, p_rival_score numeric default null,
                                     p_team_score numeric default null, p_team_comment text default null) returns void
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

  -- Bloqueo del partido ANTES de cualquier insert: las FK de ballots/ratings/award_votes/
  -- rival_ratings toman un bloqueo compartido sobre esta fila; pedir el exclusivo al final provocaba
  -- deadlock (40P01) entre dos votantes simultáneos. Así los votos del partido se serializan.
  select * into v_m from public.matches where id = p_match for update;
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
  if p_team_score is not null and (p_team_score not between 0 and 10 or mod(p_team_score * 2, 1) <> 0) then
    raise exception 'nota de equipo invalida: 0 a 10 en pasos de 0.5';
  end if;
  if char_length(btrim(p_team_comment)) > 250
     or exists (select 1 from jsonb_array_elements(p_ratings) e where char_length(btrim(e->>'comment')) > 250) then
    raise exception 'comentario demasiado largo: máximo 250 caracteres';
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

  -- DT sin chapas, maximo 3, sin duplicados y comentario <=250 los valida la tabla/trigger.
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
  if p_team_score is not null or nullif(btrim(p_team_comment), '') is not null then
    insert into public.team_ratings (match_id, score, comment)
    values (p_match, p_team_score, nullif(btrim(p_team_comment), ''));
  end if;

  -- Instantánea en vivo con CADA recibo (0056). El partido ya está bloqueado desde el principio.
  select count(*) into v_n from public.ballots where match_id = p_match;
  insert into public.match_live_snapshots (match_id, ballots_count, payload)
  values (p_match, v_n, public.live_snapshot_payload(p_match))
  on conflict (match_id, ballots_count) do nothing;
end $$;
revoke execute on function public.submit_ballot(uuid, jsonb, jsonb, numeric, numeric, text) from public, anon, authenticated;
grant execute on function public.submit_ballot(uuid, jsonb, jsonb, numeric, numeric, text) to authenticated;

-- Media y comentarios del propio equipo: mismas reglas que match_rival (votación cerrada y >= k
-- valoraciones); sin excepción en vivo. Comentarios en orden aleatorio.
create function public.match_team(p_match uuid)
returns table (avg_score numeric, comments text[])
language sql volatile security definer set search_path = '' as $$
  select round(avg(t.score), 2),
         coalesce(array_agg(t.comment order by random()) filter (where t.comment is not null), '{}')
    from public.team_ratings t
   where t.match_id = p_match and public.results_visible(p_match)
  having count(*) >= public.anon_threshold()
$$;
revoke execute on function public.match_team(uuid) from public, anon, authenticated;
grant execute on function public.match_team(uuid) to authenticated;

-- 5. Estado de la votación (solo admin): recibos y convocados en la alineación; solo números.
create function public.match_vote_status(p_match uuid)
returns table (voted int, total int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    raise exception 'solo administradores' using errcode = '42501';
  end if;
  return query
    select (select count(*)::int from public.ballots b where b.match_id = p_match),
           (select count(*)::int from public.attendance a where a.match_id = p_match);
end $$;
revoke execute on function public.match_vote_status(uuid) from public, anon, authenticated;
grant execute on function public.match_vote_status(uuid) to authenticated;

-- 4. Jugador del mes con dos categorías: 'mejor' y 'trozo' (el peor). Un recibo por categoría.
alter table public.month_ballots add column category text not null default 'mejor'
  check (category in ('mejor', 'trozo'));
alter table public.month_ballots drop constraint month_ballots_pkey;
alter table public.month_ballots add primary key (month, voter_id, category);
alter table public.month_votes add column category text not null default 'mejor'
  check (category in ('mejor', 'trozo'));

drop function public.month_candidates(date);
drop function public.submit_month_vote(date, uuid);
drop function public.month_results(date);

-- mejor: 3 con mayor media de sus 3 mejores partidos; trozo: 3 con menor media de sus 3 peores.
create function public.month_candidates(p_month date, p_category text default 'mejor')
returns table (player_id uuid, display_name text, avatar_path text, avg_top3 numeric, n_matches bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select target_id, avg_score,
           row_number() over (partition by target_id
                              order by case when p_category = 'trozo' then avg_score else -avg_score end) rn,
           count(*) over (partition by target_id) n
      from public.stat_rows()
     where played_on >= date_trunc('month', p_month)::date
       and played_on < (date_trunc('month', p_month) + interval '1 month')::date
  )
  select p.id, p.display_name, p.avatar_path, round(avg(s.avg_score), 2), max(s.n)
    from s join public.players p on p.id = s.target_id
   where s.rn <= 3 and s.n >= 2 and public.is_member() and p_category in ('mejor', 'trozo')
   group by p.id, p.display_name, p.avatar_path
   order by case when p_category = 'trozo' then round(avg(s.avg_score), 2) else -round(avg(s.avg_score), 2) end, 2, 1
   limit 3
$$;

create function public.submit_month_vote(p_month date, p_target uuid, p_category text default 'mejor') returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_closes timestamptz;
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;
  if p_category is null or p_category not in ('mejor', 'trozo') then raise exception 'categoria invalida'; end if;
  select closes_at into v_closes from public.month_polls where month = p_month;
  if not found then raise exception 'no hay votacion para ese mes'; end if;
  if now() >= v_closes then raise exception 'votacion cerrada'; end if;
  if not exists (select 1 from public.attendance a join public.matches m on m.id = a.match_id
                  where a.player_id = v_me and m.published
                    and m.played_on >= p_month and m.played_on < (p_month + interval '1 month')::date) then
    raise exception 'no asististe a ningun partido del mes';
  end if;
  if p_target is null or p_target = v_me then raise exception 'no puedes votarte'; end if;
  if not exists (select 1 from public.month_candidates(p_month, p_category) c where c.player_id = p_target) then
    raise exception 'candidato no valido';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador y categoría.
  begin
    insert into public.month_ballots (month, voter_id, category) values (p_month, v_me, p_category);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;
  insert into public.month_votes (month, target_id, category) values (p_month, p_target, p_category);
end $$;

-- Solo con votación cerrada y >= k recibos de esa categoría (si no, vacío).
create function public.month_results(p_month date, p_category text default 'mejor')
returns table (player_id uuid, display_name text, votes bigint)
language sql stable security definer set search_path = '' as $$
  select p.id, p.display_name, count(*)
    from public.month_votes v join public.players p on p.id = v.target_id
   where v.month = p_month and v.category = p_category and public.is_member()
     and exists (select 1 from public.month_polls mp where mp.month = p_month and now() >= mp.closes_at)
     and (select count(*) from public.month_ballots b where b.month = p_month and b.category = p_category)
         >= public.anon_threshold()
   group by p.id, p.display_name
   order by 3 desc, 2
$$;

revoke execute on function public.month_candidates(date, text), public.submit_month_vote(date, uuid, text),
  public.month_results(date, text) from public, anon, authenticated;
grant execute on function public.month_candidates(date, text), public.submit_month_vote(date, uuid, text),
  public.month_results(date, text) to authenticated;

-- 7. player_feedback (= 0020) + 'badges': recuento de cada chapa recibida (mismas filas visibles).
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

-- 8. market_moves (= 0051) + -3 € a quien no vino a un partido con alineación real.
--    "No vino" = cuenta activa con perfil completo (no pendiente), creada antes del día del partido
--    (o ese día), sin ninguna fila en attendance (ni jugó ni estuvo lesionado en el banquillo), que no
--    es el DT del partido ni estaba inscrito como espectador. La falta con motivo resta igual.
--    Mismo criterio de visibilidad que el resto (terminado y results_visible). market_values,
--    market_value_history y match_wrapped leen market_ledger, que a su vez lee esta función.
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
  left join public.match_reports r on r.match_id = m.id and r.player_id = a.player_id
  cross join lateral (select coalesce(r.goals - r.bicycle_goals, 0) as n) g
  where m.finished and public.results_visible(m.id)
    and (p_year is null or extract(year from m.played_on) = p_year)
  union all
  select p.id, m.id, m.jornada::int, m.played_on, (-3)::numeric(10,2), null::numeric
  from public.matches m
  join public.players p on p.active and p.profile_completed and p.user_id is not null and not p.pending
                       and p.created_at::date <= m.played_on
  where m.published and m.finished and public.results_visible(m.id)
    and (p_year is null or extract(year from m.played_on) = p_year)
    and exists (select 1 from public.attendance x where x.match_id = m.id and x.role = 'played')
    and not exists (select 1 from public.attendance x where x.match_id = m.id and x.player_id = p.id)
    and m.coach_player_id is distinct from p.id
    and not exists (select 1 from public.match_signups ms
                     where ms.match_id = m.id and ms.player_id = p.id and ms.signup_role = 'spectator')
$$;
revoke execute on function public.market_moves(int) from public, anon, authenticated;
