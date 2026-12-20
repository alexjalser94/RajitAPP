-- 0068: informe personal con la votación abierta y cierre automático del partido.
-- 1) set_match_report (misma firma, = 0055) acepta partidos publicados con la votación ya abierta
--    (now() >= voting_opens_at) o terminados; el resto de reglas no cambia.
-- 2) Interna close_match_if_complete(p_match): finished = true cuando todos los de la alineación
--    tienen recibo y todos los que jugaron tienen informe. No devuelve quién falta. Cerrar el partido
--    NO abre resultados: results_visible sigue exigiendo voting_closes_at y k recibos.
-- 3) match_vote_status devuelve también reports_missing (solo números, solo admin).

create function public.close_match_if_complete(p_match uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.matches m set finished = true
   where m.id = p_match and m.published and not m.finished
     and exists (select 1 from public.attendance a where a.match_id = p_match)
     and not exists (select 1 from public.attendance a
                      where a.match_id = p_match
                        and not exists (select 1 from public.ballots b
                                         where b.match_id = p_match and b.voter_id = a.player_id))
     and not exists (select 1 from public.attendance a
                      where a.match_id = p_match and a.role = 'played'
                        and not exists (select 1 from public.match_reports r
                                         where r.match_id = p_match and r.player_id = a.player_id));
end $$;
revoke execute on function public.close_match_if_complete(uuid) from public, anon, authenticated;

create or replace function public.set_match_report(p_match uuid, p_goals int, p_yellow int, p_red boolean,
                                        p_player uuid default null, p_own_goals int default 0,
                                        p_assists int default 0, p_red_reason text default null,
                                        p_pen_committed int default 0, p_pen_missed int default 0,
                                        p_pen_scored int default 0, p_pen_won int default 0,
                                        p_fk_goals int default 0, p_bicycle_goals int default 0,
                                        p_conceded int default 0, p_assists_to jsonb default null,
                                        p_normal_goals int default null, p_bicycle_revision int default null,
                                        p_pen_saved int default null, p_yellow_talk int default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_target uuid;
  v_role public.attendance_role;
  v_gk boolean;
  v_for int;
  v_against int;
  v_assists int;
  v_report public.match_reports;
  v_goals int;
  v_approved int;
  v_pending int;
  v_revision int;
  v_pc int := coalesce(p_pen_committed, 0);
  v_pm int := coalesce(p_pen_missed, 0);
  v_ps int := coalesce(p_pen_scored, 0);
  v_pw int := coalesce(p_pen_won, 0);
  v_fk int := coalesce(p_fk_goals, 0);
  v_bi int := coalesce(p_bicycle_goals, 0);
  v_conc int := coalesce(p_conceded, 0);
  v_sv int;
  v_yt int;
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  v_target := coalesce(p_player, v_me);
  if v_target <> v_me and not public.is_admin() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  -- Bloquea el partido: dos informes simultáneos no pueden saltarse los topes.
  select goals_for, goals_against into v_for, v_against from public.matches
   where id = p_match and published
     and (finished or (voting_opens_at is not null and now() >= voting_opens_at)) for update;
  if not found then raise exception 'partido no disponible'; end if;
  if not public.is_admin() and public.report_edit_closed(p_match) then
    raise exception 'La temporada ha terminado: ya no se pueden editar los informes. Pide a un administrador que lo corrija.';
  end if;
  select a.role, a.goalkeeper into v_role, v_gk from public.attendance a
   where a.match_id = p_match and a.player_id = v_target;
  if not found then raise exception 'no estás en la alineación'; end if;

  select * into v_report from public.match_reports r
   where r.match_id = p_match and r.player_id = v_target;
  v_revision := coalesce(v_report.bicycle_revision, 0);
  v_sv := coalesce(p_pen_saved, v_report.pen_saved, 0);
  if v_sv not between 0 and 10 then raise exception 'Indica una cantidad válida de penaltis parados.'; end if;
  if v_sv > 0 and (v_role <> 'played' or not v_gk) then
    raise exception 'solo el portero que jugó anota penaltis parados';
  end if;
  if p_normal_goals is not null then
    if p_bicycle_revision is distinct from v_revision then
      raise exception 'La solicitud de chilena ha cambiado. Recarga el partido.';
    end if;
    if p_normal_goals not between 0 and 30 or v_ps not between 0 and 10
       or v_fk not between 0 and 10 or v_bi not between 0 and 10 then
      raise exception 'Indica una cantidad válida para cada tipo de gol.';
    end if;
    v_goals := p_normal_goals + v_ps + v_fk + v_bi;
  else
    v_goals := coalesce(p_goals, 0);
    if v_goals < v_ps + v_fk + v_bi then
      raise exception 'Los goles de penalti, falta y chilena superan tus goles.';
    end if;
    if v_revision > 0 and v_bi <> v_report.bicycle_goals + v_report.bicycle_pending then
      raise exception 'La solicitud de chilena ha cambiado. Recarga el partido.';
    end if;
  end if;
  v_approved := least(coalesce(v_report.bicycle_goals, 0), v_bi);
  v_pending := v_bi - v_approved;
  if v_bi <> coalesce(v_report.bicycle_goals + v_report.bicycle_pending, 0) then
    v_revision := v_revision + 1;
  end if;

  if p_assists_to is not null then
    if jsonb_typeof(p_assists_to) <> 'array' or jsonb_array_length(p_assists_to) > 30 then
      raise exception 'formato de asistencias inválido';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e
                where jsonb_typeof(e) <> 'object'
                   or jsonb_typeof(e->'scorer') is distinct from 'string'
                   or jsonb_typeof(e->'n') is distinct from 'number'
                   or (e->>'scorer') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                   or (e->>'n')::numeric not between 1 and 30
                   or mod((e->>'n')::numeric, 1) <> 0) then
      raise exception 'formato de asistencias inválido';
    end if;
    if (select count(*) <> count(distinct (e->>'scorer')::uuid) from jsonb_array_elements(p_assists_to) e) then
      raise exception 'goleador repetido en las asistencias';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e where (e->>'scorer')::uuid = v_target) then
      raise exception 'no puedes asistirte a ti mismo';
    end if;
    if exists (select 1 from jsonb_array_elements(p_assists_to) e
                where not exists (select 1 from public.attendance a where a.match_id = p_match
                                    and a.player_id = (e->>'scorer')::uuid and a.role = 'played')) then
      raise exception 'el goleador no jugó el partido';
    end if;
    select coalesce(sum((e->>'n')::int), 0) into v_assists from jsonb_array_elements(p_assists_to) e;
  else
    -- Lo declarado: suma de enlaces (informes anteriores a 0029 sin enlaces: assists guardado).
    select coalesce((select sum(ma.n) from public.match_assists ma
                      where ma.match_id = p_match and ma.assister_id = v_target),
                    (select r.assists from public.match_reports r
                      where r.match_id = p_match and r.player_id = v_target), 0) into v_assists;
    if coalesce(p_assists, 0) <> v_assists then
      raise exception 'Indica a quién diste cada asistencia';
    end if;
  end if;

  if v_role <> 'played' and (v_goals > 0 or coalesce(p_own_goals, 0) > 0) then
    raise exception 'solo quien jugó anota goles';
  end if;
  if v_role <> 'played' and v_assists > 0 then
    raise exception 'solo quien jugó anota asistencias';
  end if;
  if v_role <> 'played' and (v_pc + v_pm + v_ps + v_pw + v_fk + v_bi + v_conc) > 0 then
    raise exception 'solo quien jugó anota penaltis, faltas, chilenas o encajados';
  end if;
  if v_conc > 0 and not v_gk then
    raise exception 'solo el portero anota goles encajados';
  end if;
  v_yt := least(coalesce(p_yellow_talk, v_report.yellow_talk, 0), coalesce(p_yellow, 0));
  if p_yellow_talk is not null and p_yellow_talk not between 0 and coalesce(p_yellow, 0) then
    raise exception 'Las amarillas por hablar no pueden superar tus amarillas.';
  end if;
  if coalesce(p_red, false) and p_red_reason is not null and p_red_reason not in ('hablar', 'patada', 'otra') then
    raise exception 'motivo de roja no válido';
  end if;
  insert into public.match_reports (match_id, player_id, goals, yellow_cards, red_card, own_goals, assists, red_reason,
                                    pen_committed, pen_missed, pen_scored, pen_won, fk_goals, bicycle_goals, bicycle_pending,
                                    bicycle_revision, goals_conceded, pen_saved, yellow_talk)
  values (p_match, v_target, v_goals, coalesce(p_yellow, 0), coalesce(p_red, false),
          coalesce(p_own_goals, 0), coalesce(v_report.assists, 0),
          case when coalesce(p_red, false) then p_red_reason end,
          v_pc, v_pm, v_ps, v_pw, v_fk, v_approved, v_pending, v_revision, v_conc, v_sv, v_yt)
  on conflict (match_id, player_id) do update
    set goals = excluded.goals, yellow_cards = excluded.yellow_cards, red_card = excluded.red_card,
        own_goals = excluded.own_goals, red_reason = excluded.red_reason,
        pen_committed = excluded.pen_committed, pen_missed = excluded.pen_missed,
        pen_scored = excluded.pen_scored, pen_won = excluded.pen_won, fk_goals = excluded.fk_goals,
        bicycle_goals = excluded.bicycle_goals, bicycle_pending = excluded.bicycle_pending,
        bicycle_revision = excluded.bicycle_revision, goals_conceded = excluded.goals_conceded,
        pen_saved = excluded.pen_saved, yellow_talk = excluded.yellow_talk;
  if p_assists_to is not null then
    delete from public.match_assists where match_id = p_match and assister_id = v_target;
    insert into public.match_assists (match_id, assister_id, scorer_id, n)
    select p_match, v_target, (e->>'scorer')::uuid, (e->>'n')::int from jsonb_array_elements(p_assists_to) e;
  end if;
  if (select sum(goals) from public.match_reports where match_id = p_match) > v_for then
    raise exception '%', case when v_for = 0 and v_against = 0
      then 'El marcador del partido aún es 0-0: guarda el informe sin goles y edítalo cuando se publique el resultado.'
      else format('Los goles de los jugadores superan el marcador (%s).', v_for) end;
  end if;
  if (select sum(own_goals) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles en propia superan los goles en contra (%).', v_against;
  end if;
  -- Recalcula lo que cuenta en todo el partido (cualquier informe puede habilitar o dejar
  -- pendientes asistencias de otros). Los informes sin enlaces conservan su assists (pre-0029).
  update public.match_assists ma set counted = e.counted
    from public.effective_assists(p_match) e
   where ma.match_id = p_match and ma.assister_id = e.assister_id and ma.scorer_id = e.scorer_id
     and ma.counted is distinct from e.counted;
  update public.match_reports r
     set assists = coalesce((select sum(ma.counted) from public.match_assists ma
                              where ma.match_id = r.match_id and ma.assister_id = r.player_id), 0)
   where r.match_id = p_match
     and (exists (select 1 from public.match_assists ma where ma.match_id = r.match_id and ma.assister_id = r.player_id)
          or (r.player_id = v_target and p_assists_to is not null));
  -- Tope global sobre lo EFECTIVO: las pendientes no bloquean a terceros.
  if (select sum(assists) from public.match_reports where match_id = p_match) > v_for then
    raise exception 'Las asistencias superan los goles del marcador (%).', v_for;
  end if;
  -- Tope, no igualdad: puede haber goles encajados sin portero informado.
  if (select sum(goals_conceded) from public.match_reports where match_id = p_match) > v_against then
    raise exception 'Los goles encajados superan los goles en contra (%).', v_against;
  end if;
  perform public.close_match_if_complete(p_match);
end $$;

create or replace function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb, p_rival_score numeric default null,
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
  perform public.close_match_if_complete(p_match);
end $$;

drop function public.match_vote_status(uuid);
create function public.match_vote_status(p_match uuid)
returns table (voted int, total int, reports_missing int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    raise exception 'solo administradores' using errcode = '42501';
  end if;
  return query
    select (select count(*)::int from public.ballots b where b.match_id = p_match),
           (select count(*)::int from public.attendance a where a.match_id = p_match),
           (select count(*)::int from public.attendance a
             where a.match_id = p_match and a.role = 'played'
               and not exists (select 1 from public.match_reports r
                                where r.match_id = p_match and r.player_id = a.player_id));
end $$;
revoke execute on function public.match_vote_status(uuid) from public, anon, authenticated;
grant execute on function public.match_vote_status(uuid) to authenticated;
