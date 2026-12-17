-- RajitAPP 0023: catálogo ampliado de trofeos (por temporada = año natural) y trofeos de temporada.
-- Las notas y chapas solo se cuentan en partidos que stat_rows() expone para ese jugador
-- (resultados visibles y k >= anon_threshold); nunca se devuelve un voto individual.
-- Sin triggers sobre ratings/award_votes/ballots: todo se evalúa al llamar a my_trophies.

alter table public.trophies
  add column season boolean not null default false,
  add column revocable boolean not null default false;

update public.trophies set label = 'Primer ÑVP' where key = 'vaya_dia_1';

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable) values
  ('constante',      'Constante',                          '⏱️', '', 11, false, false),
  ('bocas',          'Bocas',                              '🗣️', '', 12, false, true),
  ('rompepiernas',   'Rompepiernas',                       '🦵', '', 13, false, true),
  ('rey_tangana',    'Rey de la tangana',                  '🧨', '', 14, false, false),
  ('saco_boxeo',     'Saco de boxeo',                      '🥊', '', 15, false, false),
  ('diana',          'Diana',                              '🎯', '', 16, false, false),
  ('mis_amigos',     'Mis amigos siempre juegan',          '🤝', '', 17, false, false),
  ('pep_guardiola',  'Pep Guardiola',                      '🧠', '', 18, false, false),
  ('juanma_miranda', 'Juanma Miranda',                     '📉', '', 19, false, false),
  ('pitichi',        'Pitichi',                            '⚽', '', 20, false, true),
  ('pablo_alfaro',   'Pablo Alfaro',                       '🟥', '', 21, false, true),
  ('jirafa',         'Jirafa',                             '🦒', '', 22, false, false),
  ('nirafa',         'Ñirafa',                             '🥅', '', 23, false, false),
  ('metela_tu',      'Métela tú que a mí me da la risa',   '👟', '', 24, false, true),
  ('vaya_dia_3',     'Triple ÑVP',                         '🤡', '', 25, false, false),
  ('goat',           'GOAT',                               '🐐', '', 26, true,  false),
  ('el_elegido',     'El elegido',                         '🏆', '', 27, true,  false),
  ('omnipresente',   'Omnipresente',                       '👁️', '', 28, true,  false),
  ('tu_quien_eres',  '¿Tú quién eres?',                    '🤷', '', 29, true,  false),
  ('la_12',          'La 12',                              '📣', '', 30, true,  false);

-- Temporada cerrada: hay partidos ese año y todos terminados, jugados y con la votación cerrada.
create function public.season_closed(p_year int) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.matches where extract(year from played_on) = p_year)
     and not exists (select 1 from public.matches
                      where extract(year from played_on) = p_year
                        and (not finished or played_on > current_date or voting_closes_at > now()))
$$;

-- INTERNA (sin grant): estado de cada trofeo para un jugador y año.
create function public.trophy_status(p_player uuid, p_year int)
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
           count(*) filter (where r.score between 0 and 3) low,
           coalesce(sum((select count(*) from unnest(r.badges) k where k = 'mecha_corta')), 0) mecha
      from s join public.ratings r on r.match_id = s.match_id and r.target_id = p_player and r.kind = 'player'
  ), rep as (
    select coalesce(sum(r.goals), 0) goals, coalesce(sum(r.assists), 0) assists,
           count(*) filter (where r.red_card) reds,
           count(*) filter (where r.red_reason = 'hablar') hablar,
           count(*) filter (where r.red_reason = 'patada') patada
      from public.match_reports r join ym on ym.id = r.match_id where r.player_id = p_player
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
             where a.role = 'played' and ym.finished and ym.goals_against = 0) porterias0,
           exists (select 1 from ym join public.attendance a on a.match_id = ym.id and a.player_id = p_player
                    where a.role = 'played' and ym.finished and ym.goals_against >= 6) nirafa,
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
           exists (select 1 from spec where player_id = p_player and n = (select max(n) from spec)) la12
  )
  select t.k, coalesce(t.ok, false) from st, rt, rep, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado),
    ('constante', st.constante), ('bocas', rep.hablar >= 1), ('rompepiernas', rep.patada >= 1),
    ('rey_tangana', rt.mecha >= 10), ('saco_boxeo', rt.neg >= 10), ('diana', rt.low >= 10),
    ('mis_amigos', st.dt >= 5), ('pep_guardiola', st.dt_w >= 3), ('juanma_miranda', st.dt_l >= 3),
    ('pitichi', rep.goals >= 15), ('pablo_alfaro', rep.reds >= 2), ('jirafa', st.porterias0 >= 3),
    ('nirafa', st.nirafa), ('metela_tu', rep.assists >= 10), ('vaya_dia_3', st.vds >= 3),
    ('goat', st.goat and st.closed), ('el_elegido', st.elegido and st.closed),
    ('omnipresente', st.omni and st.closed), ('tu_quien_eres', st.quien and st.closed),
    ('la_12', st.la12 and st.closed)
  ) t(k, ok)
$$;

revoke execute on function public.season_closed(int), public.trophy_status(uuid, int) from public, anon, authenticated;
grant execute on function public.season_closed(int) to authenticated;

-- Misma firma y salida. Concede lo que esté en ok en cualquier año con partidos y retira los
-- revocables (salen de match_reports, que se pueden corregir) que ya no estén en ok en ninguno.
create or replace function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_ok text[];
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(v_me, yr.y) ts
   where ts.ok;
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   using public.trophies t
   where pt.player_id = v_me and t.key = pt.trophy_key and t.revocable and not (pt.trophy_key = any (v_ok));
  return query
  -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
  select t.key, t.label, t.emoji, t.descripcion,
         case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                    where r.target_id = v_me and r.avg_score < 0)
              then null else pt.unlocked_at end
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;
