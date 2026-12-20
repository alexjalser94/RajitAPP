-- RajitAPP 0070:
-- 1) Usuarios con punto: players.username admite '.' (3-20 de a-z, 0-9, _ y .; sin empezar ni
--    acabar en '.' ni '..'). Actualiza la restricción y complete_profile (misma firma).
-- 2) set_my_attendance (misma firma): un espectador que pulsa 'Voy' pasa a signup_role 'player'.
-- 3) Premios en vivo (p_live = true): MVP, Dandy y ÑVP se eligen SOLO entre objetivos con al menos
--    anon_threshold() valoraciones (antes el más votado sin k quedaba descartado y no había premio).
--    Las medias en vivo siguen con k = 1 (0056); el modo final no cambia.
-- 4) Invitaciones reutilizables: invites.redeemed_count (nº de altas, sin vínculo con jugadores
--    ni votos); redeem_invite (misma firma) bloquea siempre FOR UPDATE (con FOR SHARE + update
--    habría deadlock entre dos altas simultáneas) e incrementa el contador.
-- 5) set_match_report (misma firma, = 0068): p_assists_to con como máximo 7 goleadores.

-- 1) Usuarios con punto.
alter table public.players drop constraint players_username_check;
alter table public.players add constraint players_username_check
  check (char_length(username) between 3 and 20 and username ~ '^[a-z0-9_]+(\.[a-z0-9_]+)*$');

create or replace function public.complete_profile(p_username text, p_positions public.player_position[], p_avatar_path text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_email text;
begin
  if v_me is null then raise exception 'sin jugador' using errcode = '42501'; end if;
  perform public.check_profile(p_positions, p_avatar_path);
  perform public.check_avatar(p_avatar_path);
  if p_username is null or char_length(p_username) not between 3 and 20
     or p_username !~ '^[a-z0-9_]+(\.[a-z0-9_]+)*$' then
    raise exception 'usuario invalido: 3-20 de a-z, 0-9, _ y .';
  end if;
  if exists (select 1 from public.players where username = p_username and id <> v_me) then
    raise exception 'usuario en uso';
  end if;
  select email into v_email from auth.users where id = auth.uid();
  if v_email is distinct from p_username || '@' || public.synthetic_domain() then
    raise exception 'el usuario debe coincidir con el de acceso';
  end if;
  update public.players
     set username = p_username, positions = p_positions, avatar_path = p_avatar_path,
         profile_completed = true
   where id = v_me;
end $$;
revoke execute on function public.complete_profile(text, public.player_position[], text) from public, anon;
grant execute on function public.complete_profile(text, public.player_position[], text) to authenticated;

-- 2) Espectador que va a jugar.
create or replace function public.set_my_attendance(p_match uuid, p_going boolean, p_reason text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_role text;
  v_status text;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform 1 from public.matches
   where id = p_match and played_on >= current_date and not finished for update;
  if not found then raise exception 'partido no disponible para inscripcion'; end if;
  if p_going is null then raise exception 'respuesta no válida'; end if;
  if p_reason is not null and (p_going or p_reason not in ('viaje', 'lesion', 'familia', 'trabajo', 'otro')) then
    raise exception 'motivo de ausencia no válido';
  end if;
  if exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'ya estás en la alineación';
  end if;
  select signup_role, status into v_role, v_status from public.match_signups
   where match_id = p_match and player_id = v_me for update;
  if v_status = 'attended' then raise exception 'ya estás en la alineación'; end if;
  if p_going and v_role = 'coach' then raise exception 'El DT lo confirma el admin.'; end if;
  insert into public.match_signups as s (match_id, player_id, signup_role, status, absence_reason)
  values (p_match, v_me, 'player', case when p_going then 'approved' else 'absent' end, p_reason)
  on conflict (match_id, player_id) do update
    set status = excluded.status, absence_reason = excluded.absence_reason,
        signup_role = case when p_going and s.signup_role = 'spectator' then 'player' else s.signup_role end;
end $$;
revoke execute on function public.set_my_attendance(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.set_my_attendance(uuid, boolean, text) to authenticated;

-- 3) Premios: candidatos con >= k valoraciones también en vivo.
create or replace function public.mvp_winners(p_match uuid, p_live boolean)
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

create or replace function public.match_award_winners(p_match uuid, p_live boolean)
returns table (match_id uuid, award public.award, target_id uuid)
language sql stable security definer set search_path = '' as $$
  with visible_match as materialized (
    select m.id from public.matches m where m.id = p_match and (p_live or public.results_visible(m.id))
  ), rated_targets as (
    select r.match_id, r.target_id, avg(r.score) avg_score from public.ratings r
      join visible_match vm on vm.id = r.match_id
     where r.kind = 'player'
     group by r.match_id, r.target_id
    having count(*) >= public.anon_threshold()
  ), mvp as materialized (
    select w.match_id, w.target_id from public.mvp_winners(p_match, p_live) w
  ), dandy_ranked as (
    -- Final (0054): el más votado sin media visible deja el partido sin Dandy.
    -- En vivo (0070): solo compiten los que tienen media visible.
    select av.match_id, av.target_id, rt.avg_score,
           row_number() over (partition by av.match_id
             order by count(*) desc, rt.avg_score desc nulls last, av.target_id) position
      from public.award_votes av
      join visible_match vm on vm.id = av.match_id
      left join rated_targets rt on rt.match_id = av.match_id and rt.target_id = av.target_id
     where av.award = 'dandy' and (not p_live or rt.target_id is not null)
     group by av.match_id, av.target_id, rt.avg_score
  ), dandy as materialized (
    select d.match_id, d.target_id from dandy_ranked d
     where d.position = 1 and d.avg_score is not null
  ), vaya_candidates as (
    select rt.match_id, rt.target_id, rt.avg_score from rated_targets rt
     where not exists (select 1 from mvp w where w.match_id = rt.match_id and w.target_id = rt.target_id)
       and not exists (select 1 from dandy w where w.match_id = rt.match_id and w.target_id = rt.target_id)
  ), vaya as (
    select v.match_id, v.target_id from (
      select vc.match_id, vc.target_id,
             row_number() over (partition by vc.match_id
               order by count(*) desc, vc.avg_score asc, vc.target_id) position
        from public.award_votes av join vaya_candidates vc using (match_id, target_id)
       where av.award = 'vaya_dia'
       group by vc.match_id, vc.target_id, vc.avg_score
    ) v where v.position = 1
  )
  select m.match_id, 'mvp'::public.award, m.target_id from mvp m
  union all
  select d.match_id, 'dandy'::public.award, d.target_id from dandy d
  union all
  select v.match_id, 'vaya_dia'::public.award, v.target_id from vaya v
$$;
revoke execute on function public.match_award_winners(uuid, boolean) from public, anon, authenticated;

-- 4) Contador de altas de invitaciones reutilizables.
alter table public.invites add column redeemed_count int not null default 0 check (redeemed_count >= 0);

create or replace function public.redeem_invite(p_code text, p_display_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.invites;
  v_email text;
  v_user text;
  v_id uuid;
begin
  if v_uid is null then raise exception 'no autenticado' using errcode = '42501'; end if;
  if exists (select 1 from public.players where user_id = v_uid) then
    raise exception 'ya tienes jugador';
  end if;
  select * into v_inv from public.invites where code = p_code for update;
  if not found or v_inv.expires_at <= now()
     or (not v_inv.reusable and v_inv.used_at is not null) then
    raise exception 'invitacion invalida o caducada';
  end if;
  select email into v_email from auth.users where id = v_uid;
  if v_email is null or v_email not like ('%@' || public.synthetic_domain()) then
    raise exception 'cuenta sin email sintetico';
  end if;
  v_user := split_part(v_email, '@', 1);

  if v_inv.player_id is null then
    insert into public.players (user_id, username, display_name, full_name, is_admin)
    values (v_uid, v_user, '@' || v_user, p_display_name, v_inv.is_admin)
    returning id into v_id;
  else
    update public.players set user_id = v_uid, username = v_user, display_name = '@' || v_user,
                              full_name = p_display_name, is_admin = is_admin or v_inv.is_admin
     where id = v_inv.player_id and user_id is null returning id into v_id;
    if v_id is null then raise exception 'jugador ya vinculado'; end if;
  end if;

  if v_inv.reusable then
    update public.invites set redeemed_count = redeemed_count + 1 where code = p_code;
  else
    update public.invites set used_by = v_uid, used_at = now() where code = p_code;
  end if;
  return v_id;
end $$;
revoke execute on function public.redeem_invite(text, text) from public, anon;
grant execute on function public.redeem_invite(text, text) to authenticated;

-- 5) set_match_report (= 0068) con tope de 7 goleadores en p_assists_to.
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
    if jsonb_typeof(p_assists_to) <> 'array' then
      raise exception 'formato de asistencias inválido';
    end if;
    if jsonb_array_length(p_assists_to) > 7 then
      raise exception 'Máximo 7 goleadores en las asistencias.';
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
