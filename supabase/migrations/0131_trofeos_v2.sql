-- 0131 (v1.0.31): trofeos secretos que faltaban de las specs v2 de retos, contrato y objetivos (23; sort 313-335).
-- Solo datos persistidos; sin tablas de voto ni recompensa. Las expectativas (§13) ya estaban completas en 0119.
set local statement_timeout = 0;  -- db push: el backfill no debe cortarse

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  -- Retos (7)
  ('sin_miedo_exito', 'Sin miedo al éxito', '🦁', 'Aceptar 10 retos seguidos sin rechazar ninguno.', 313, false, false, true, false),
  ('cobrador_frac', 'El cobrador del frac', '🎩', 'Ganar 100 € en retos.', 314, false, false, true, false),
  ('hacienda_me_persigue', 'Hacienda me persigue', '🏦', 'Perder 100 € en retos.', 315, false, false, true, true),
  ('john_wick', 'John Wick', '🔫', 'Ganar 3 revanchas.', 316, false, false, true, false),
  ('verdugo', 'Verdugo', '🪓', 'Ganar 10 retos seguidos.', 317, false, false, true, false),
  ('mucho_ruido', 'Mucho ruido y pocas nueces', '🌰', 'Perder 5 retos seguidos propuestos por ti.', 318, false, false, true, true),
  ('justicia_poetica', 'Justicia poética', '📜', 'Ganar a tu bestia negra.', 319, false, false, true, false),
  -- Contrato (14)
  ('contrato_primero', 'Mi primer contrato', '📄', 'Recibir tu primer contrato.', 320, false, false, true, false),
  ('contrato_negociador', 'El negociador', '🤝', 'Aceptar tu primera oferta de renovación.', 321, false, false, true, false),
  ('contrato_blindado', 'Blindado', '🛡️', 'Firmar un contrato blindado.', 322, false, false, true, false),
  ('contrato_intocable', 'El intocable del club', '🚫', 'Seguir como Intocable durante 5 partidos jugados.', 323, false, false, true, false),
  ('contrato_franquicia', 'Jugador franquicia', '🏟️', 'Alcanzar el rol de jugador franquicia.', 324, false, false, true, false),
  ('contrato_patrimonio', 'Patrimonio deportivo', '🗿', 'Alcanzar el rol de patrimonio.', 325, false, false, true, false),
  ('contrato_expediente', 'El expediente', '🗂️', 'Que el club te abra un expediente.', 326, false, false, true, true),
  ('contrato_segunda', 'Segunda oportunidad', '🌱', 'Rehabilitarte tras una crisis contractual.', 327, false, false, true, false),
  ('contrato_resurreccion', 'La resurrección contractual', '⚰️', 'Pasar de Transferible a Intocable en la misma temporada.', 328, false, false, true, false),
  ('contrato_estable', 'Situación estable', '🪨', 'Mantener el mismo rol durante 10 partidos jugados.', 329, false, false, true, false),
  ('contrato_ascensor', 'El ascensor', '🛗', 'Pasar por 5 roles distintos en una temporada.', 330, false, false, true, false),
  ('contrato_despacho', 'Vuelta al despacho', '🚪', 'Recuperarte de dos crisis en una temporada.', 331, false, false, true, false),
  ('contrato_coleccion', 'Coleccionista de contratos', '🗄️', 'Tener 5 temporadas con contrato archivado.', 332, false, false, true, false),
  ('contrato_abismo', 'Del abismo al blindaje', '🧗', 'Pasar de un contrato de última oportunidad a estrella o blindado la temporada siguiente.', 333, false, false, true, false),
  -- Objetivos (2)
  ('obj_galactico', 'Galáctico de contrato', '🌌', 'Cumplir 5 objetivos legendarios.', 334, false, false, true, false),
  ('obj_sin_miedo', 'Sin miedo al papel', '🖋️', 'Firmar 5 objetivos distintos difíciles o legendarios y cumplir 3.', 335, false, false, true, false);

-- Interna (sin grant). Cada fuente se evalúa una sola vez. challenge_results_core y no challenge_results (sin mercado).
-- shortcut: cobrador/hacienda suman la apuesta nominal, no la recortada por el suelo de valor; si el suelo llega a
-- pesar, habrá que persistir el importe pagado.
create function public.trophy_status_extra(p_player uuid)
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
          group by gl.season_id having count(distinct gl.fam) >= 5 and count(*) filter (where gl.result = 'completed') >= 3))
    ) v(k, ok)
$$;
revoke all on function public.trophy_status_extra(uuid) from public, anon, authenticated;

-- = my_trophies de 0119 + trophy_status_extra y 7 exclusiones más en Colón.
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
                                      'contrato_ascensor', 'contrato_despacho', 'contrato_abismo')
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
    select r.id, v.key, true from public.trophy_status_extra(r.id) v where v.ok
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
