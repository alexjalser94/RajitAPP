-- 0134 (v1.0.34): misiones especiales (claves sp_*, spec §10) y 4 trofeos secretos de misiones (§13, sort 336-339).
-- No cambia cond de ninguna clave anterior ni mission_check: lo ya asignado se evalúa igual.
set local statement_timeout = 0;  -- db push: el backfill no debe cortarse

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  ('agente_camaleon', 'Agente camaleón', '🦎', 'Completar misiones de 8 familias diferentes.', 336, false, false, true, false),
  ('enemigo_rutina', 'Enemigo de la rutina', '🎲', 'Completar 10 misiones distintas.', 337, false, false, true, false),
  ('contra_viento', 'Contra viento y clasificación', '🌪️', 'Completar 5 misiones contra rivales muy difíciles.', 338, false, false, true, false),
  ('especialista_redencion', 'Especialista en redención', '🕊️', 'Completar 5 misiones de corrección de defectos.', 339, false, false, true, false);

-- = 0115 + especiales al final.
create or replace function public.mission_templates()
returns table (key text, role text, family text, semantic text, sens numeric, cond jsonb, grid jsonb, name text, goal text)
language sql immutable set search_path = '' as $$
  select * from (values
    ('nota_min', 'player', 'valoraciones', 'nota', 1.0, '{"score_ge":"t"}'::jsonb,
     '[{"t":5},{"t":5.5},{"t":6},{"t":6.5},{"t":7},{"t":7.5},{"t":8},{"t":8.5},{"t":9},{"t":9.5}]'::jsonb,
     'Nota mínima', 'Nota de al menos {t}'),
    ('no_nvp', 'player', 'valoraciones', 'no_nvp', 0.5, '{"not_vaya":true}', '[{}]', 'Hoy no toca', 'No ser el ÑVP'),
    ('mvp', 'player', 'premios', 'mvp', 1.0, '{"mvp":true}', '[{}]', 'Hombre del partido', 'Ser el MVP'),
    ('dandy', 'player', 'premios', 'dandy', 0.5, '{"dandy":true}', '[{}]', 'Elegancia municipal', 'Ser el Dandy'),
    ('goles_min', 'player', 'goles', 'goles', 1.0, '{"goals_ge":"g"}', '[{"g":1},{"g":2},{"g":3}]',
     'Olfato de gol', 'Marcar al menos {g} gol(es)'),
    ('asis_min', 'player', 'asistencias', 'asistencias', 1.0, '{"assists_ge":"a"}', '[{"a":1},{"a":2},{"a":3}]',
     'Servicio a domicilio', 'Dar al menos {a} asistencia(s)'),
    ('gol_y_asis', 'player', 'colectivo', 'gol_y_asis', 1.0, '{"goals_ge":"g","assists_ge":"a"}', '[{"g":1,"a":1}]',
     'Todoterreno', 'Al menos {g} gol y {a} asistencia'),
    ('sin_tarjetas', 'player', 'disciplina', 'tarjetas', 0.0, '{"cards_eq0":true}', '[{}]', 'Buen ciudadano', 'Sin tarjetas'),
    ('sin_lios', 'player', 'disciplina', 'sin_lios', 0.0, '{"no_pen_og":true}', '[{}]',
     'No la líes', 'Sin penalti cometido ni gol en propia'),
    ('delta_min', 'player', 'mercado', 'mercado', 1.0, '{"delta_ge":"x"}', '[{"x":1},{"x":3},{"x":5},{"x":8}]',
     'Inversor inteligente', 'Variación deportiva de valor de al menos {x} €'),
    ('corrige_escopeta', 'player', 'correccion', 'corrige:escopeta', 1.0, '{"badge_le":"escopeta"}', '[{}]',
     'Calibrando la mirilla', 'Chapa Escopeta de feria como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_mecha_corta', 'player', 'correccion', 'corrige:mecha_corta', 1.0, '{"badge_le":"mecha_corta"}', '[{}]',
     'Respira hondo', 'Chapa Mecha corta como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_coladero', 'player', 'correccion', 'corrige:coladero', 1.0, '{"badge_le":"coladero"}', '[{}]',
     'Cierra la puerta', 'Chapa Coladero como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_fundido', 'player', 'correccion', 'corrige:fundido', 1.0, '{"badge_le":"fundido"}', '[{}]',
     'Respira por la nariz', 'Chapa Fundido como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_dos_zurdos', 'player', 'correccion', 'corrige:dos_zurdos', 1.0, '{"badge_le":"dos_zurdos"}', '[{}]',
     'Operación pie derecho', 'Chapa Dos pies izquierdos como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('corrige_desaparecido', 'player', 'correccion', 'corrige:desaparecido', 1.0, '{"badge_le":"desaparecido"}', '[{}]',
     'Aparece', 'Chapa Desaparecido como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('refuerza_muro', 'player', 'defensa', 'refuerza:muro', 1.0, '{"badge_ge":"muro"}', '[{}]',
     'Muro de Berlín', 'Chapa Muro infranqueable al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('refuerza_pulmon', 'player', 'resistencia', 'refuerza:pulmon', 1.0, '{"badge_ge":"pulmon"}', '[{}]',
     'Pulmón de acero', 'Chapa Pulmón infinito al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('refuerza_equipo', 'player', 'chapas_pos', 'refuerza:equipo', 1.0, '{"badge_ge":"equipo"}', '[{}]',
     'Espíritu de equipo', 'Chapa Jugador de equipo al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('refuerza_mago', 'player', 'chapas_pos', 'refuerza:mago', 1.0, '{"badge_ge":"mago"}', '[{}]',
     'Magia', 'Chapa Mago del balón al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('mirilla', 'player', 'correccion', 'corrige:escopeta', 1.0, '{"badge_le":"escopeta","goals_ge":"g"}', '[{"g":1}]',
     'Mirilla ajustada', 'Marcar y chapa Escopeta de feria como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('impulsos', 'player', 'disciplina', 'corrige:mecha_corta', 1.0, '{"badge_le":"mecha_corta","cards_eq0":true}', '[{}]',
     'Control de impulsos', 'Sin tarjetas y chapa Mecha corta como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('gk_encaja', 'goalkeeper', 'porteria', 'encaja', 1.0, '{"ga_le":"g"}', '[{"g":0},{"g":1},{"g":2}]',
     'Candado', 'Encajar como mucho {g} gol(es)'),
    ('gk_pulpo', 'goalkeeper', 'porteria', 'refuerza:pulpo', 1.0, '{"badge_ge":"pulpo"}', '[{}]',
     'El pulpo', 'Chapa Pulpo al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('gk_salvador', 'goalkeeper', 'porteria', 'refuerza:salvador', 1.0, '{"badge_ge":"salvador"}', '[{}]',
     'San Casillas', 'Chapa Salvador al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('gk_mantequilla', 'goalkeeper', 'correccion', 'corrige:mantequilla', 1.0, '{"badge_le":"mantequilla"}', '[{}]',
     'Guantes nuevos', 'Chapa Manos de mantequilla como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('dt_no_perder', 'coach', 'direccion', 'no_perder', 1.0, '{"not_lose":true}', '[{}]', 'No eres Guardiola', 'No perder'),
    ('dt_ganar', 'coach', 'direccion', 'ganar', 1.0, '{"win":true}', '[{}]', 'Tres puntitos', 'Ganar'),
    ('dt_margen', 'coach', 'direccion', 'margen', 1.0, '{"margin_ge":"d"}', '[{"d":2},{"d":3},{"d":5}]',
     'Baño táctico', 'Ganar por al menos {d} goles'),
    ('dt_autobus', 'coach', 'direccion', 'autobus', 1.0, '{"win":true,"clean":true}', '[{}]', 'Autobús municipal', 'Ganar sin encajar'),
    ('sp_leyenda', 'player', 'especial', 'leyenda', 1.0, '{"score_ge":"t"}', '[{}]', 'Operación leyenda', 'Iguala tu mejor registro: nota de al menos {t}'),
    ('sp_navidad', 'player', 'especial', 'navidad', 1.0, '{"score_ge":"t"}', '[{}]', 'Operación Navidad', 'Turrón y fútbol: nota de al menos {t}'),
    ('sp_companeros', 'player', 'especial', 'companeros', 1.0, '{"assists_ge":"a","badge_ge":"equipo"}', '[{}]', 'Operación compañeros', 'Dar al menos {a} asistencia(s) y chapa Jugador de equipo al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('sp_david', 'player', 'especial', 'david', 1.0, '{"mvp":true}', '[{}]', 'David contra Goliat', 'Ser el MVP ante uno de los grandes'),
    ('sp_gigantes', 'player', 'especial', 'gigantes', 1.0, '{"win":true,"score_ge":"t"}', '[{}]', 'Mata gigantes', 'Ganar al líder y nota de al menos {t}'),
    ('sp_supervivencia', 'player', 'especial', 'supervivencia', 1.0, '{"score_ge":"t"}', '[{}]', 'Operación supervivencia', 'Nota de al menos {t}'),
    ('sp_colista', 'player', 'especial', 'colista', 1.0, '{"win":true,"score_ge":"t"}', '[{}]', 'Trampa del colista', 'Ganar al colista y nota de al menos {t}'),
    ('sp_contemplaciones', 'player', 'especial', 'contemplaciones', 1.0, '{"goals_ge":"g"}', '[{}]', 'Sin contemplaciones', 'Marcar al menos {g} gol(es)'),
    ('sp_trampa', 'player', 'especial', 'trampa', 1.0, '{"score_ge":"t"}', '[{}]', 'Partido trampa', 'Nota de al menos {t}'),
    ('sp_barro', 'player', 'especial', 'barro', 1.0, '{"badge_ge":"muro"}', '[{}]', 'La batalla del barro', 'Chapa Muro infranqueable al menos en el {pct} % de tus valoraciones (con 10 votantes, al menos {ej10c})'),
    ('sp_golpe', 'player', 'especial', 'golpe', 1.0, '{"goals_ge":"g","assists_ge":"a"}', '[{}]', 'Golpe sobre la mesa', 'Al menos {g} gol y {a} asistencia'),
    ('sp_redencion_escopeta', 'player', 'especial', 'redencion', 1.0, '{"score_ge":"t","badge_le":"escopeta"}', '[{}]', 'Operación redención', 'Nota de al menos {t} y chapa Escopeta de feria como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('sp_redencion_mecha_corta', 'player', 'especial', 'redencion', 1.0, '{"score_ge":"t","badge_le":"mecha_corta"}', '[{}]', 'Operación redención', 'Nota de al menos {t} y chapa Mecha corta como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('sp_redencion_coladero', 'player', 'especial', 'redencion', 1.0, '{"score_ge":"t","badge_le":"coladero"}', '[{}]', 'Operación redención', 'Nota de al menos {t} y chapa Coladero como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('sp_redencion_fundido', 'player', 'especial', 'redencion', 1.0, '{"score_ge":"t","badge_le":"fundido"}', '[{}]', 'Operación redención', 'Nota de al menos {t} y chapa Fundido como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('sp_redencion_dos_zurdos', 'player', 'especial', 'redencion', 1.0, '{"score_ge":"t","badge_le":"dos_zurdos"}', '[{}]', 'Operación redención', 'Nota de al menos {t} y chapa Dos pies izquierdos como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('sp_redencion_desaparecido', 'player', 'especial', 'redencion', 1.0, '{"score_ge":"t","badge_le":"desaparecido"}', '[{}]', 'Operación redención', 'Nota de al menos {t} y chapa Desaparecido como mucho en el {pct} % de tus valoraciones (con 10 votantes, como mucho {ej10})'),
    ('sp_numancia', 'coach', 'especial', 'numancia', 1.0, '{"not_lose":true}', '[{}]', 'Numancia', 'Ganar o empatar ante un grande'),
    ('sp_gk_autobus', 'goalkeeper', 'especial', 'autobus', 1.0, '{"clean":true}', '[{}]', 'El autobús', 'Portería a cero')
  ) v(key, role, family, semantic, sens, cond, grid, name, goal)
$$;

-- = 0115 + especiales (un candidato cada una) y dt_autobus solo con rival difícil.
create or replace function public.mission_pick_v2(p_match uuid, p_player uuid, p_role text, p_ctx jsonb, p_rival jsonb)
returns table (mission_key text, difficulty text, params jsonb)
language plpgsql stable security definer set search_path = '' as $$
declare
  prm jsonb := public.mission_params();
  v2 jsonb := prm->'v2';
  v_day date;
  v_kick timestamptz;
  v_rc text := 'field';
  v_trole text := 'player';
  v_k int := case when coalesce((p_rival->>'reliable')::boolean, false) then coalesce((p_rival->>'k')::int, 0) else 0 end;
  -- 0134: puestos para las especiales; solo con clasificación fiable.
  v_pos int := case when coalesce((p_rival->>'reliable')::boolean, false) then (p_rival->>'rival_pos')::int end;
  v_own int := case when coalesce((p_rival->>'reliable')::boolean, false) then (p_rival->>'own_pos')::int end;
  v_teams int := (p_rival->>'n')::int;
  v_band jsonb;
  v_n int; v_c int;
  v_last text[]; v_lastfam text; v_all text[];
  v_cand jsonb; v_pool jsonb;
  v_relax int; v_w int;
  v_lvl text; v_fam text; v_key text;
  v_row jsonb;
begin
  select m.played_on, coalesce(m.voting_opens_at - interval '1 hour', m.played_on + coalesce(m.kickoff, time '00:00'))
    into v_day, v_kick from public.matches m where m.id = p_match;
  if not found then return; end if;
  if p_role = 'coach' then
    v_rc := 'coach'; v_trole := 'coach';
  elsif (select count(*) filter (where x.rc = 'gk') >= 2
           from (select r->>'rc' rc from jsonb_array_elements(coalesce(p_ctx, '[]')) r
                  where r->>'p' = p_player::text and r->>'rc' in ('gk', 'field') and (r->>'d')::date < v_day
                  order by r->>'d' desc, r->>'k' desc nulls last, r->>'m' desc limit 3) x)
        and coalesce((select coalesce(m.voting_opens_at, m.played_on + time '01:00') - interval '25 hours' >= s.gk_since
                        from public.matches m cross join private.mission_seed s where m.id = p_match), false)
        and public.mission_hash(p_match, p_player, 'g') < (prm->>'gk_share')::numeric then
    v_rc := 'gk'; v_trole := 'goalkeeper'; -- regla de portero de 0106
  end if;

  v_band := public.mission_band(p_player, p_match);

  -- Participaciones válidas previas (no anuladas), más recientes primero; v1 usa su clave como semántica.
  select coalesce(array_agg(z.sk order by z.rn), '{}'), (array_agg(z.fam order by z.rn))[1] into v_last, v_lastfam
    from (select coalesce(a.params->>'_sk', a.mission_key) sk, a.params->>'_fam' fam,
                 row_number() over (order by m.played_on desc, m.kickoff desc nulls last, m.id desc) rn
            from public.mission_assignments a join public.matches m on m.id = a.match_id
           where a.player_id = p_player and a.match_id <> p_match and m.played_on < v_day
             and a.settled_status is distinct from 'void') z
   where z.rn <= 10;
  select coalesce(array_agg(distinct coalesce(a.params->>'_sk', a.mission_key)), '{}') into v_all
    from public.mission_assignments a join public.matches m on m.id = a.match_id
   where a.player_id = p_player and a.match_id <> p_match and m.played_on < v_day;

  -- Candidatos estimados en una sola consulta de conjunto.
  with rws as (
    select r->>'p' p, (r->>'d')::date d, r->>'k' k, r->>'m' m, r->'f' f
      from jsonb_array_elements(coalesce(p_ctx, '[]')) r
     where r->>'rc' = v_rc and (r->>'d')::date < v_day
  ), rk as (select rws.*, row_number() over (partition by rws.p order by rws.d desc, rws.k desc nulls last, rws.m desc) rn from rws
  ), own as materialized (
    select rk.rn, rk.f from rk where rk.p = p_player::text and rk.rn <= (v2->>'n_recent')::int + (v2->>'n_prev')::int
  ), oth as materialized (
    select rk.p, rk.f from rk where rk.p <> p_player::text and rk.rn <= (v2->>'role_window')::int
  ), tp as (select t.* from public.mission_templates() t where t.role = v_trole
      and (t.key <> 'dt_autobus' or v_k > 0) -- 0134: solo ante rival difícil
  ), st as ( -- 0134: hitos propios para las especiales (habitual con >= habitual_min)
    select count(x.s) total, max(x.s) best,
           avg(x.s) filter (where x.rn <= (v2->>'n_recent')::int) h,
           count(x.s) filter (where x.rn <= (v2->>'n_recent')::int) hn,
           (array_agg(x.s order by x.rn) filter (where x.s is not null))[1] last_s,
           coalesce((array_agg(x.vaya order by x.rn) filter (where x.s is not null))[1], false) last_vaya,
           avg(x.g) filter (where x.rn <= (v2->>'n_recent')::int and x.rep) goals
      from (select rk.rn, (rk.f->>'s')::numeric s, (rk.f->>'vaya')::boolean vaya, (rk.f->>'g')::numeric g,
                   (rk.f->>'rep')::boolean rep
              from rk where rk.p = p_player::text) x
  ), bh as ( -- 0134: frecuencia reciente de cada chapa que usan las especiales
    select b.badge,
           avg(coalesce((o.f->'b'->>b.badge)::numeric, 0) / (o.f->>'n')::numeric) h,
           count(*) filter (where coalesce((o.f->'b'->>b.badge)::int, 0) > 0) app
      from (select distinct coalesce(t.cond->>'badge_le', t.cond->>'badge_ge') badge from tp t where t.family = 'especial') b
      join own o on o.rn <= (v2->>'n_recent')::int and (o.f->>'n')::int >= (v2->>'badge_min_n')::int
     where b.badge is not null
     group by b.badge
  ), worst as ( -- negativa más frecuente
    select bh.badge from bh join tp t on t.family = 'especial' and t.cond->>'badge_le' = bh.badge
     where bh.app >= (v2->>'defect_min')::int
     order by bh.h desc, bh.badge limit 1
  ), esp as ( -- un candidato como mucho por especial; umbral sin datos => fuera
    select t.key, t.family, t.semantic, t.sens, t.cond, z.prm
      from tp t cross join st
      left join bh on bh.badge = coalesce(t.cond->>'badge_le', t.cond->>'badge_ge')
      cross join lateral (
        select case when st.hn >= (v2->>'habitual_min')::int then least(10, (floor(st.h * 2) + 1) / 2) end sup,
               case when st.hn >= (v2->>'habitual_min')::int then ceil(st.h * 2) / 2 end alc,
               (v2->>'badge_step_bp')::int step) u
      cross join lateral (
        select jsonb_strip_nulls(jsonb_build_object(
                 't', trim_scale(case when t.key = 'sp_leyenda' then st.best
                           when t.key in ('sp_gigantes', 'sp_colista') then u.alc
                           when t.cond ? 'score_ge' then u.sup end),
                 'g', case when t.key = 'sp_contemplaciones' then least(3, greatest(1, ceil(st.goals)))
                           when t.cond ? 'goals_ge' then 1 end,
                 'a', case when t.cond ? 'assists_ge' then 1 end,
                 'bp', case when t.cond ? 'badge_ge' then least(10000, (floor(bh.h * 10000 / u.step) + 1) * u.step)::int
                            when t.cond ? 'badge_le' then greatest(0, (ceil(bh.h * 10000 / u.step) - 1) * u.step)::int end)) prm) z
     where t.family = 'especial'
       -- cada condición con umbral necesita el suyo: con uno nulo, el AND podría dar «fallada» en vez de sin dato
       and (not t.cond ? 'score_ge' or z.prm ? 't') and (not t.cond ? 'goals_ge' or z.prm ? 'g')
       and (not t.cond ?| array['badge_le', 'badge_ge'] or z.prm ? 'bp')
       and case t.semantic
             when 'leyenda' then st.total >= (v2->>'habitual_min')::int and st.best - st.h <= 1.5
             when 'navidad' then extract(month from v_day) = 12
             when 'companeros' then true
             when 'david' then v_k = 2
             when 'supervivencia' then v_k = 2
             when 'numancia' then v_k = 2
             when 'autobus' then v_k > 0
             when 'barro' then v_k > 0
             when 'gigantes' then v_pos = 1
             when 'colista' then v_pos = v_teams
             when 'contemplaciones' then v_k < 0
             when 'trampa' then v_k < 0 and v_pos is distinct from v_teams
             when 'golpe' then v_pos < v_own
             when 'redencion' then (st.last_s < 4 or st.last_vaya)
                                   and t.cond->>'badge_le' = (select worst.badge from worst)
           end
  ), bk as (
    select t.key, coalesce(t.cond->>'badge_le', t.cond->>'badge_ge') bkey, t.cond ? 'badge_le' neg,
           h.h, h.hn, h.app
      from tp t
      cross join lateral (
        select avg(coalesce((o.f->'b'->>coalesce(t.cond->>'badge_le', t.cond->>'badge_ge'))::numeric, 0) / (o.f->>'n')::numeric)
                 filter (where (o.f->>'n')::int >= (v2->>'badge_min_n')::int) h,
               count(*) filter (where (o.f->>'n')::int >= (v2->>'badge_min_n')::int) hn,
               count(*) filter (where coalesce((o.f->'b'->>coalesce(t.cond->>'badge_le', t.cond->>'badge_ge'))::int, 0) > 0) app
          from own o where o.rn <= (v2->>'n_recent')::int) h
     where (t.cond ? 'badge_le' or t.cond ? 'badge_ge') and t.family <> 'especial'
  ), cand as (
    select t.key, t.family, t.semantic, t.sens, t.cond, g.value prm, null::numeric h, null::bigint hn, 0::bigint app
      from tp t cross join jsonb_array_elements(t.grid) g
     where not (t.cond ? 'badge_le' or t.cond ? 'badge_ge') and t.family <> 'especial'
    union all
    select esp.key, esp.family, esp.semantic, esp.sens, esp.cond, esp.prm, null::numeric, null::bigint, 0::bigint from esp
    union all
    select t.key, t.family, t.semantic, t.sens, t.cond, g.value || jsonb_build_object('bp', z.bp), bk.h, bk.hn, bk.app
      from tp t join bk on bk.key = t.key cross join jsonb_array_elements(t.grid) g
      cross join lateral (
        -- Negativas: solo con presencia habitual (>= defect_min de las recientes); umbral nunca por encima del habitual.
        select distinct (floor(bk.h * (1 - r) * 10000 / (v2->>'badge_step_bp')::int) * (v2->>'badge_step_bp')::int)::int bp
          from unnest(array[0, 0.2, 0.35, 0.5]::numeric[]) r
         where bk.neg and bk.app >= (v2->>'defect_min')::int and bk.h > 0
        union
        select 0 where bk.neg and bk.app >= (v2->>'defect_min')::int and bk.h > 0
        union
        select distinct least(10000, ceil((bk.h + r) * 10000 / (v2->>'badge_step_bp')::int) * (v2->>'badge_step_bp')::int)::int
          from unnest(array[0.05, 0.10, 0.20]::numeric[]) r
         where not bk.neg and bk.hn > 0) z
  ), est as (
    select c.*, o.p_rec, o.n_rec, o.p_prev, o.n_prev, ro.p_rol, ro.obs, ro.np
      from cand c
      cross join lateral (
        select avg(q.ok::int) filter (where q.rn <= (v2->>'n_recent')::int) p_rec,
               count(q.ok) filter (where q.rn <= (v2->>'n_recent')::int) n_rec,
               avg(q.ok::int) filter (where q.rn > (v2->>'n_recent')::int) p_prev,
               count(q.ok) filter (where q.rn > (v2->>'n_recent')::int) n_prev
          from (select o.rn, public.mission_check(c.cond, c.prm, o.f) ok from own o) q) o
      cross join lateral (
        select avg(q.ok::int) p_rol, count(q.ok) obs, count(distinct q.p) filter (where q.ok is not null) np
          from (select o.p, public.mission_check(c.cond, c.prm, o.f) ok from oth o) q) ro
  ), ps as (
    select e.*, e.n_rec + e.n_prev n,
           case when e.n_rec > 0 and e.n_prev > 0
                  then (v2->>'w_recent')::numeric * e.p_rec + (1 - (v2->>'w_recent')::numeric) * e.p_prev
                else coalesce(e.p_rec, e.p_prev) end p_ind,
           e.obs >= (v2->>'role_min_obs')::int and e.np >= (v2->>'role_min_players')::int rol_ok
      from est e
  ), sv as (
    select ps.*,
           case when ps.rol_ok and ps.n > 0
                  then (ps.n * ps.p_ind + (v2->>'pseudo')::numeric * ps.p_rol) / (ps.n + (v2->>'pseudo')::numeric)
                when ps.rol_ok then ps.p_rol
                when ps.n >= (v2->>'min_ind')::int then ps.p_ind end p_s,
           case when ps.rol_ok and ps.n > 0 then 'mixta' when ps.rol_ok then 'rol'
                when ps.n >= (v2->>'min_ind')::int then 'baja' end conf
      from ps
  ), pc as (
    select sv.*, public.mission_rival_adjust(sv.p_s, v_k, sv.sens) p from sv where sv.p_s is not null
  ), cl as (
    select pc.*, (select l.key from jsonb_each(v2->'bounds') l
                   where pc.p >= (l.value->>0)::numeric
                     and (pc.p < (l.value->>1)::numeric or (l.key = 'facil' and pc.p <= (l.value->>1)::numeric))) lvl
      from pc
  )
  select coalesce(jsonb_agg(jsonb_build_object('key', cl.key, 'fam', cl.family, 'sk', cl.semantic, 'prm', cl.prm,
                    'p', cl.p, 'conf', cl.conf, 'lvl', cl.lvl, 'app', cl.app,
                    'h', case when cl.hn >= (v2->>'habitual_min')::int then (round(cl.h * 20) * 5)::int end)), '[]')
    into v_cand
    from cl
   where cl.lvl is not null and not (cl.prm ? 'bp' and (cl.prm->>'bp')::int = 0 and cl.lvl <> 'legendaria');

  -- Variedad con relajación progresiva (traza en _relax).
  for i in 0..4 loop
    v_relax := i; -- la variable del for no sobrevive al bucle
    v_w := case v_relax when 0 then (v2->>'sem_window')::int when 1 then (v2->>'sem_window')::int when 2 then 3
                         when 3 then 1 else 0 end;
    select coalesce(jsonb_agg(c), '[]') into v_pool from jsonb_array_elements(v_cand) c
     where not (c->>'sk' = any (v_last[1:v_w]))
       and (v_relax > 0 or v_lastfam is null or c->>'fam' is distinct from v_lastfam);
    exit when jsonb_array_length(v_pool) > 0;
  end loop;

  if jsonb_array_length(v_pool) = 0 then
    -- Incorporación: catálogo provisional fácil, sin historial suficiente.
    return query
    select t.key, 'facil'::text,
           (case when t.key = 'nota_min' then '{"t":5}'::jsonb else '{}'::jsonb end)
           || jsonb_build_object('_v', 2, '_conf', 'catalogo', '_why', 'incorporacion', '_k', v_k, '_relax', 0,
                                 '_sk', t.semantic, '_fam', t.family)
      from public.mission_templates() t
     where t.key = any (case when p_role = 'coach' then array['dt_no_perder'] else array['no_nvp', 'sin_tarjetas', 'nota_min'] end)
     order by t.key
     offset floor(public.mission_hash(p_match, p_player, 'T2')
                  * case when p_role = 'coach' then 1 else 3 end)::int limit 1;
    return;
  end if;

  -- Nivel: pesos adaptativos de los niveles representados, renormalizados.
  select z.lvl into v_lvl from (
    select l.lvl, sum(l.w) over (order by l.i) cum, sum(l.w) over () tot
      from (select i, (array['facil', 'media', 'dificil', 'legendaria'])[i] lvl,
                   (public.mission_level_weights(v_band, array(select distinct c->>'lvl' from jsonb_array_elements(v_pool) c))
                      ->>(array['facil', 'media', 'dificil', 'legendaria'])[i])::numeric w
              from generate_series(1, 4) i) l
     where l.w > 0) z
   where z.cum > public.mission_hash(p_match, p_player, 'L2') * z.tot order by z.cum limit 1;
  if v_lvl is null then
    select c->>'lvl' into v_lvl from jsonb_array_elements(v_pool) c order by c->>'lvl' limit 1;
  end if;

  -- Familia ponderada según el rival.
  select z.fam into v_fam from (
    select f.fam, sum(f.w) over (order by f.fam) cum, sum(f.w) over () tot
      from (select distinct c->>'fam' fam,
                   coalesce((v2->'fam_w'->(case when v_k > 0 then 'hard' when v_k < 0 then 'easy' end)->>(c->>'fam'))::numeric, 1) w
              from jsonb_array_elements(v_pool) c where c->>'lvl' = v_lvl) f) z
   where z.cum > public.mission_hash(p_match, p_player, 'F2') * z.tot order by z.cum limit 1;

  -- Plantilla ponderada por novedad x defecto.
  select z.key into v_key from (
    select t.key, sum(t.w) over (order by t.key) cum, sum(t.w) over () tot
      from (select c->>'key' key,
                   max(case when c->>'sk' = any (v_last[1:(v2->>'sem_window')::int]) then (v2->'novelty'->>'relax')::numeric
                            when not (c->>'sk' = any (v_all)) then (v2->'novelty'->>'never')::numeric
                            when not (c->>'sk' = any (v_last)) then (v2->'novelty'->>'old')::numeric
                            else (v2->'novelty'->>'mid')::numeric end
                       * case when c->>'sk' like 'corrige:%' and (c->>'app')::int >= (v2->>'defect_min')::int
                              then (v2->>'defect_mult')::numeric else 1 end) w
              from jsonb_array_elements(v_pool) c where c->>'lvl' = v_lvl and c->>'fam' = v_fam group by 1) t) z
   where z.cum > public.mission_hash(p_match, p_player, 'T2') * z.tot order by z.cum limit 1;

  -- Umbral: el de probabilidad más cercana al centro del nivel.
  select c into v_row from jsonb_array_elements(v_pool) c
   where c->>'lvl' = v_lvl and c->>'key' = v_key
   order by abs((c->>'p')::numeric - ((v2->'bounds'->v_lvl->>0)::numeric + (v2->'bounds'->v_lvl->>1)::numeric) / 2), c->>'prm'
   limit 1;

  return query select v_key, v_lvl,
    (v_row->'prm') || jsonb_strip_nulls(jsonb_build_object('_v', 2, '_p', round((v_row->>'p')::numeric, 4),
      '_conf', v_row->>'conf', '_k', v_k, '_relax', v_relax, '_why', 'normal', '_sk', v_row->>'sk', '_fam', v_fam,
      '_h', v_row->'h'));
end $$;

-- = 0115 pasando también los puestos del snapshot.
create or replace function public.mission_pick(p_match uuid, p_player uuid, p_role text, p_ctx jsonb default null)
returns table (mission_key text, difficulty text, params jsonb)
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.mission_v2(p_match) then
    return query select * from public.mission_pick_v2(p_match, p_player, p_role,
      coalesce(p_ctx->'_v2', public.mission_v2_ctx()),
      coalesce(p_ctx->'_rv'->(p_match::text),
               (select jsonb_build_object('k', c.k, 'reliable', c.reliable, 'rival_pos', c.rival_pos,
                                         'own_pos', c.own_pos, 'n', c.n) from public.mission_match_context c
                 where c.match_id = p_match),
               public.mission_rival_calc(p_match)));
  else
    return query select * from public.mission_pick_v1(p_match, p_player, p_role, p_ctx);
  end if;
end $$;

-- = 0131 + 4 trofeos de misiones (solo lee lo ya fijado; no recalcula mission_results).
create or replace function public.trophy_status_extra(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with cr as materialized (
    select c.sender_id = p_player mine, c.stake, x.parent_id is not null rematch,
           case when c.sender_id = p_player then c.receiver_id else c.sender_id end rival,
           case when c.state = 'draw' then 'd' when c.winner_id = p_player then 'w' else 'l' end res,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id, c.challenge_id) o
      -- correlacionada a propósito: sin retos propios g sale vacía y la función (cara) no se ejecuta
      from (select null::uuid m where exists (select 1 from public.challenges y
              where y.status = 'accepted' and p_player in (y.sender_id, y.receiver_id))) g
      cross join lateral public.challenge_results_core(g.m) c
      join public.challenges x on x.id = c.challenge_id
      join public.matches m on m.id = c.match_id
     where p_player in (c.sender_id, c.receiver_id) and c.state in ('win', 'draw')
  ), prev as materialized (  -- derrotas previas contra cada rival en el momento de cada reto
    select a.o, a.rival, a.res, b.rival prival, count(*) n
      from cr a join cr b on b.o < a.o and b.res = 'l'
     where a.res = 'w'
     group by a.o, a.rival, a.res, b.rival
  ), rsp as (  -- respuestas a retos recibidos
    select c.status, row_number() over (order by c.decided_at, c.id) i
      from public.challenges c where c.receiver_id = p_player and c.status in ('accepted', 'rejected')
  ), ev as materialized (
    select e.season_id, e.event_type, e.new_role, e.new_status, m.played_on dia,
           row_number() over (order by m.played_on, m.jornada nulls last, e.created_at, e.id) o
      from public.contract_events e left join public.matches m on m.id = e.match_id
     where e.player_id = p_player and e.voided_at is null
  ), pj as materialized (
    select m.played_on dia, sw.id sid
      from public.attendance a join public.matches m on m.id = a.match_id
      join public.season_windows() sw on m.played_on >= sw.lo and m.played_on < sw.hi
     where a.player_id = p_player and a.role = 'played' and m.published and m.finished and not m.cancelled
  ), tramo as (  -- vigencia de cada estado / rol hasta el siguiente cambio de la misma temporada
    select 'estado' k, ev.season_id, ev.new_status v, ev.dia,
           lead(ev.dia) over (partition by ev.season_id order by ev.o) hasta
      from ev where ev.event_type = 'estado'
    union all
    select 'rol', ev.season_id, ev.new_role, ev.dia, lead(ev.dia) over (partition by ev.season_id order by ev.o)
      from ev where ev.event_type in ('emitido', 'rol')
  ), dur as (
    select t.k, t.v,
           (select count(*) from pj where pj.sid = t.season_id and pj.dia >= t.dia
               and (t.hasta is null or pj.dia < t.hasta)) n
      from tramo t
  ), ofe as materialized (
    select o.season_id, o.offer_type, s.n
      from public.contract_offers o
      join (select x.id, row_number() over (order by x.starts_on) n from public.seasons x) s on s.id = o.season_id
     where o.player_id = p_player and o.status = 'accepted'
  ), gl as materialized (
    select g.season_id, g.difficulty, g.result, coalesce(g.params->>'family', g.template_key) fam
      from public.season_goals g where g.player_id = p_player
  ), mi as materialized ( -- 0134: misiones ya fijadas como cumplidas
    select a.params->>'_fam' fam, coalesce(a.params->>'_sk', a.mission_key) sk, a.params->>'_k' k
      from public.mission_assignments a where a.player_id = p_player and a.settled_status = 'completed'
  )
  select v.k, coalesce(v.ok, false)
    from (values
      ('sin_miedo_exito', exists (select 1 from (
          select rsp.i - row_number() over (order by rsp.i) g from rsp where rsp.status = 'accepted') z
        group by z.g having count(*) >= 10)),
      ('cobrador_frac', (select sum(cr.stake) from cr where cr.res = 'w') >= 100),
      ('hacienda_me_persigue', (select sum(cr.stake) from cr where cr.res = 'l') >= 100),
      ('john_wick', (select count(*) from cr where cr.res = 'w' and cr.rematch) >= 3),
      ('verdugo', exists (select 1 from (
          select cr.o - row_number() over (order by cr.o) g from cr where cr.res = 'w') z
        group by z.g having count(*) >= 10)),
      ('mucho_ruido', exists (select 1 from (
          select y.res, y.i - row_number() over (partition by y.res order by y.i) g
            from (select cr.res, row_number() over (order by cr.o) i from cr where cr.mine) y) z
        where z.res = 'l' group by z.g having count(*) >= 5)),
      -- bestia negra (como 0125): el rival con más derrotas tuyas, mínimo 2, antes del encuentro
      ('justicia_poetica', exists (select 1 from prev p where p.prival = p.rival and p.n >= 2
          and p.n = (select max(q.n) from prev q where q.o = p.o))),
      ('contrato_primero', exists (select 1 from ev where ev.event_type = 'emitido')),
      ('contrato_negociador', exists (select 1 from ofe)),
      ('contrato_blindado', exists (select 1 from ofe where ofe.offer_type = 'blindado')),
      ('contrato_intocable', exists (select 1 from dur where dur.k = 'estado' and dur.v in ('intocable', 'intransferible') and dur.n >= 5)),
      ('contrato_franquicia', exists (select 1 from ev where ev.new_role = 'franquicia')),
      ('contrato_patrimonio', exists (select 1 from ev where ev.new_role = 'patrimonio')),
      ('contrato_expediente', exists (select 1 from ev
          where ev.new_status in ('revision', 'ultima_oportunidad', 'transferible', 'rescision_recomendada'))),
      ('contrato_segunda', exists (select 1 from ev where ev.event_type = 'rehabilitado')),
      ('contrato_resurreccion', exists (select 1 from ev a join ev b on b.season_id = a.season_id and b.o > a.o
          where a.new_status = 'transferible' and b.new_status in ('intocable', 'intransferible'))),
      ('contrato_estable', exists (select 1 from dur where dur.k = 'rol' and dur.n >= 10)),
      ('contrato_ascensor', exists (select 1 from ev where ev.new_role is not null
          group by ev.season_id having count(distinct ev.new_role) >= 5)),
      ('contrato_despacho', exists (select 1 from ev where ev.event_type = 'rehabilitado'
          group by ev.season_id having count(*) >= 2)),
      ('contrato_coleccion', (select count(distinct ev.season_id) from ev where ev.event_type = 'archivado') >= 5),
      ('contrato_abismo', exists (select 1 from ofe a join ofe b on b.n = a.n + 1
          where a.offer_type in ('ultima_oportunidad', 'supervivencia') and b.offer_type in ('estrella', 'blindado'))),
      ('obj_galactico', (select count(*) from gl where gl.difficulty = 'legendaria' and gl.result = 'completed') >= 5),
      ('obj_sin_miedo', exists (select 1 from gl where gl.difficulty in ('dificil', 'legendaria')
          group by gl.season_id having count(distinct gl.fam) >= 5 and count(*) filter (where gl.result = 'completed') >= 3)),
      ('agente_camaleon', (select count(distinct mi.fam) from mi) >= 8),
      ('enemigo_rutina', (select count(distinct mi.sk) from mi) >= 10),
      ('contra_viento', (select count(*) from mi where mi.k = '2') >= 5),
      ('especialista_redencion', (select count(*) from mi where mi.sk like 'corrige:%' or mi.sk = 'redencion') >= 5)
    ) v(k, ok)
$$;

-- = 0131 + contra_viento fuera de Cristóbal Colón.
create or replace function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_ok text[];
  v_meta constant text[] := array['caza_tesoros', 'cristobal_colon', 'el_antiheroe'];
  v_meta_ok text[] := '{}';
  v_n int;
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  -- 0107: caché de records_book (trofeos de récords). Un fallo no tumba el resto de trofeos.
  begin
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning 'my_trophies records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(v_me, yr.y) ts
   where ts.ok;
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v2(v_me) v where v.ok), '{}');
  -- 0119: v5 = v4 (0103) + A8 + Humómetro + prensa.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v5(v_me) v where v.ok), '{}');
  -- 0131: retos, contrato y objetivos v2.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_extra(v_me) v where v.ok), '{}');
  v_ok := v_ok || coalesce((select array_agg(distinct h.trophy_key) from public.honorary_trophies h
                             where h.player_id = v_me), '{}');
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   using public.trophies t
   where pt.player_id = v_me and t.key = pt.trophy_key and t.revocable
     and not (pt.trophy_key = any (v_ok)) and not (pt.trophy_key = any (v_meta));
  -- Meta: se calculan sobre los demás trofeos ya concedidos.
  select count(*) into v_n from public.player_trophies pt
   where pt.player_id = v_me and not (pt.trophy_key = any (v_meta));
  if v_n >= 25 then v_meta_ok := array['caza_tesoros']; end if;
  if (select count(*) from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
       where pt.player_id = v_me and t.negative) >= 10 then
    v_meta_ok := v_meta_ok || array['el_antiheroe'];
  end if;
  if not exists (select 1 from public.trophies t
                  -- Sin negativos ni el_antiheroe (meta de negativos): decisión del dueño.
                  -- 0103: tampoco los que exigen un premio negativo (dos_caras_mes, amado_odiado, renacimiento, cambio_turno).
                  -- 0107: tampoco los 5 de récords (revocables) ni perfeccion_forma.
                  -- 0119: tampoco los del Humómetro que obligan a pronosticar mal a propósito.
                  where not t.honorary and not t.negative
                    and t.key not in ('cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno',
                                      'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros',
                                      'perfeccion_forma',
                                      'humo_resurreccion', 'humo_personalidad', 'humo_globo', 'humo_perfil_bajo',
                                      -- 0131: exigen haber perdido o caído antes.
                                      'john_wick', 'justicia_poetica', 'contrato_segunda', 'contrato_resurreccion',
                                      'contrato_ascensor', 'contrato_despacho', 'contrato_abismo',
                                      -- 0134: depende del calendario de rivales.
                                      'contra_viento')
                    and not (t.key = any (v_meta_ok))
                    and not exists (select 1 from public.player_trophies pt
                                     where pt.player_id = v_me and pt.trophy_key = t.key
                                       and not (pt.trophy_key = any (v_meta)))) then
    v_meta_ok := v_meta_ok || array['cristobal_colon'];
  end if;
  insert into public.player_trophies (player_id, trophy_key)
  select v_me, k from unnest(v_meta_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   where pt.player_id = v_me and pt.trophy_key = any (v_meta) and not (pt.trophy_key = any (v_meta_ok));
  return query
  -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
  -- Secreto no conseguido: sin key real, nombre, emoji ni regla.
  select case when t.secret and pt.unlocked_at is null then 'secreto_' || t.sort else t.key end,
         case when t.secret and pt.unlocked_at is null then 'Trofeo secreto' else t.label end,
         case when t.secret and pt.unlocked_at is null then '❓' else t.emoji end,
         case when t.secret and pt.unlocked_at is null then '' else t.descripcion end,
         case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                    where r.target_id = v_me and r.avg_score < 0)
              then null else pt.unlocked_at end
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;

-- Backfill: lo ya cumplido entra visto (sin sobres). Sesión simulada: results_visible exige miembro.
do $$
declare r record;
begin
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into public.player_trophies (player_id, trophy_key, seen)
    select r.id, v.key, true from public.trophy_status_extra(r.id) v
     where v.ok and v.key in ('agente_camaleon', 'enemigo_rutina', 'contra_viento', 'especialista_redencion')
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
