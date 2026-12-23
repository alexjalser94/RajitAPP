-- RajitAPP 0107 (v1.0.6, A8): 37 trofeos secretos de retos, estado de forma y récords históricos (sort 250-286).
-- * Fuentes visibles y ya expuestas: challenge_results (0090, solo estados finales win/draw) y challenges (rechazos
--   del propio jugador), form_series (0091, round(f)) y records_book (0092/0103, holders con player_id).
--   Jamás ratings, award_votes, month_votes, gala_votes/ballots ni private.*.
-- * Retos y forma no son revocables. Los 5 de récords SÍ (revocable = true): my_trophies los retira al perder el récord.
-- * Lecturas simples elegidas (el doc no precisa más):
--   - «seguidos» en retos = retos disputados (win/draw) en orden de partido; un empate corta la racha.
--   - neto de retos = +stake por victoria, -stake por derrota.
--   - «en 10 partidos» (resurrección/héroe a villano) = como mucho 10 partidos jugados entre una y otra forma.
--   - rachas/subidas de forma = partidos consecutivos con forma calculada (f no nula).
--   - mi_mejor_version = nueva forma máxima propia en un partido jugado posterior al 20.º.
--   - termometro_roto = en una misma temporada, una subida de >= 25 y una caída de >= 25 (entre dos partidos cualesquiera).
--   - récords «a la vez» = claves de records_book con el jugador entre sus holders ahora mismo; negativos = la lista
--     de abajo (lib/records.ts); el resto con dueño jugador son positivos (los de equipo no tienen dueño).
-- * Coste: records_book cuesta ~1,1 s con 30 partidos (> 300 ms). Se cachea en records_cache (RLS sin políticas ni
--   grants; TTL 3 min como phase_c_freeze) que refresca my_trophies; los 5 de récords pueden ir hasta 3 min por detrás.
--   form_series y challenge_results se materializan una vez por llamada.
set local statement_timeout = 0; -- db push: backfill/precalentado no deben cortarse

create table public.records_cache (
  id int primary key default 1 check (id = 1),
  j jsonb not null default '[]',
  at timestamptz not null default '-infinity'
);
alter table public.records_cache enable row level security;
revoke all on public.records_cache from public, anon, authenticated;
insert into public.records_cache default values;

-- Interna (sin grant). Solo recalcula si el caché caducó; el UPDATE bloquea la fila, así que dos llamadas a la vez
-- no recalculan dos veces (la segunda reevalúa el WHERE y no hace nada). records_book exige sesión de miembro.
create function public.records_cache_refresh() returns void
language sql volatile security definer set search_path = '' as $$
  update public.records_cache set j = public.records_book(), at = now()
   where id = 1 and at < now() - interval '3 minutes'
$$;
revoke all on function public.records_cache_refresh() from public, anon, authenticated;

insert into public.trophies (key, label, emoji, descripcion, sort, season, revocable, secret, negative) values
  -- Retos (15)
  ('gladiador',             'Gladiador',                    '⚔️', 'Disputar tu primer reto.', 250, false, false, true, false),
  ('espartaco',             'Espartaco',                    '🛡️', 'Ganar tu primer reto.', 251, false, false, true, false),
  ('maximo_decimo_meridio', 'Máximo Décimo Meridio',        '🦁', 'Ganar 10 retos.', 252, false, false, true, false),
  ('invicto_retos',         'Invicto',                      '💪', 'Ganar 5 retos seguidos.', 253, false, false, true, false),
  ('saco_retos',            'Saco de boxeo de los retos',   '🥊', 'Perder 5 retos seguidos.', 254, false, false, true, true),
  ('tu_padre',              'Tu padre',                     '👨‍👦', 'Ganar 3 retos al mismo rival.', 255, false, false, true, false),
  ('paternidad_confirmada', 'Paternidad confirmada',        '🧬', 'Ganar 5 retos al mismo rival.', 256, false, false, true, false),
  ('complejo_inferioridad', 'Complejo de inferioridad',     '😔', 'Perder 5 retos contra el mismo rival.', 257, false, false, true, true),
  ('el_cobarde',            'El cobarde',                   '🐔', 'Rechazar 10 retos.', 258, false, false, true, true),
  ('nadie_me_quiere',       'Nadie me quiere',              '💔', 'Que te rechacen 10 retos.', 259, false, false, true, true),
  ('el_pacificador',        'El pacificador',               '🕊️', 'Empatar 5 retos.', 260, false, false, true, false),
  ('el_atracador',          'El atracador',                 '💰', 'Ganar 50 € netos en retos.', 261, false, false, true, false),
  ('la_ruina',              'La ruina',                     '💸', 'Perder 50 € netos en retos.', 262, false, false, true, true),
  ('coleccionista_retos',   'Coleccionista de retos',       '🎴', 'Ganar un reto en cada modalidad.', 263, false, false, true, false),
  ('la_venganza',           'La venganza',                  '🗡️', 'Ganar un reto a quien te había ganado 3 veces antes.', 264, false, false, true, false),
  -- Estado de forma (17)
  ('esta_pasando',          'Está pasando',                 '📶', 'Alcanzar 75 de forma.', 265, false, false, true, false),
  ('modo_dios',             'Modo Dios',                    '🔥', 'Alcanzar 85 de forma.', 266, false, false, true, false),
  ('forma_elegido',         'El elegido de la forma',       '🔱', 'Alcanzar 95 de forma.', 267, false, false, true, false),
  ('perfeccion_forma',      'Perfección',                   '🎯', 'Alcanzar 100 de forma.', 268, false, false, true, false),
  ('codigo_rojo',           'Código rojo',                  '🚨', 'Bajar de 25 de forma.', 269, false, false, true, true),
  ('desahuciado',           'Desahuciado',                  '🛏️', 'Bajar de 15 de forma.', 270, false, false, true, true),
  ('ultimo_aliento',        'Último aliento',               '🫁', 'Bajar de 5 de forma.', 271, false, false, true, true),
  ('resurreccion_divina',   'Resurrección divina',          '😇', 'Pasar de menos de 15 a más de 85 de forma en 10 partidos.', 272, false, false, true, false),
  ('heroe_villano',         'De héroe a villano',           '🦹', 'Pasar de más de 85 a menos de 15 de forma en 10 partidos.', 273, false, false, true, true),
  ('ave_fenix',             'Ave Fénix',                    '🐦‍🔥', 'Mejorar la forma 5 partidos seguidos.', 274, false, false, true, false),
  ('titanic',               'Titanic',                      '🚢', 'Empeorar la forma 5 partidos seguidos.', 275, false, false, true, true),
  ('fuego_eterno',          'Fuego eterno',                 '☄️', 'Mantener 85 o más de forma 10 partidos seguidos.', 276, false, false, true, false),
  ('edad_hielo',            'La edad de hielo',             '🧊', 'Estar por debajo de 25 de forma 10 partidos seguidos.', 277, false, false, true, true),
  ('incombustible',         'Incombustible',                '🔋', 'Mantener 65 o más de forma 20 partidos seguidos.', 278, false, false, true, false),
  ('cuesta_abajo',          'Cuesta abajo y sin frenos',    '🛷', 'Estar por debajo de 35 de forma 10 partidos seguidos.', 279, false, false, true, true),
  ('mi_mejor_version',      'Mi mejor versión',             '🆙', 'Batir tu mejor forma después de 20 partidos jugados.', 280, false, false, true, false),
  ('termometro_roto',       'Termómetro roto',              '🌡️', 'Subir y bajar al menos 25 puntos de forma en una misma temporada.', 281, false, false, true, false),
  -- Récords históricos (5, revocables)
  ('hombre_record',         'Hombre récord',                '📖', 'Tener 5 récords históricos a la vez.', 282, false, true, true, false),
  ('dueno_historia',        'Dueño de la historia',         '📜', 'Tener 10 récords históricos a la vez.', 283, false, true, true, false),
  ('orgullo_libros',        'El orgullo de los libros',     '🏵️', 'Tener 5 récords positivos a la vez.', 284, false, true, true, false),
  ('verguenza_libros',      'La vergüenza de los libros',   '🙈', 'Tener 5 récords negativos a la vez.', 285, false, true, true, true),
  ('jekyll_libros',         'Doctor Jekyll y Mr. Hyde',     '🧪', 'Tener 3 récords positivos y 3 negativos a la vez.', 286, false, true, true, false);

-- Interna (sin grant): solo las ramas nuevas. La usan trophy_status_v5 y el backfill (que así no recalcula v4).
create function public.trophy_status_a8(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with cr as materialized (
    select c.challenge_id, c.modality, c.stake,
           case when c.sender_id = p_player then c.receiver_id else c.sender_id end rival,
           case when c.state = 'draw' then 'd' when c.winner_id = p_player then 'w' else 'l' end res,
           row_number() over (order by m.played_on, m.jornada nulls last, m.id, c.challenge_id) o
      from public.challenge_results(null) c join public.matches m on m.id = c.match_id
     where p_player in (c.sender_id, c.receiver_id) and c.state in ('win', 'draw')
  ), crun as (
    select z.res, max(z.n) best
      from (select y.res, count(*) n
              from (select cr.res, cr.o - row_number() over (partition by cr.res order by cr.o) g from cr) y
             group by y.res, y.g) z
     group by z.res
  ), ret as (
    select
      (select count(*) from cr) dis,
      (select count(*) from cr where res = 'w') wins,
      (select count(*) from cr where res = 'd') draws,
      coalesce((select best from crun where res = 'w'), 0) rw,
      coalesce((select best from crun where res = 'l'), 0) rl,
      coalesce((select max(n) from (select count(*) n from cr where res = 'w' group by rival) z), 0) wr,
      coalesce((select max(n) from (select count(*) n from cr where res = 'l' group by rival) z), 0) lr,
      coalesce((select sum(case res when 'w' then stake when 'l' then -stake else 0 end) from cr), 0) net,
      (select count(distinct modality) from cr where res = 'w') = 10 colec,
      exists (select 1 from cr w where w.res = 'w'
               and (select count(*) from cr l where l.rival = w.rival and l.res = 'l' and l.o < w.o) >= 3) venganza,
      (select count(*) from public.challenges c where c.receiver_id = p_player and c.status = 'rejected') rej_given,
      (select count(*) from public.challenges c where c.sender_id = p_player and c.status = 'rejected') rej_got
  ), fs as materialized (
    select round(s.f) v, s.ord, s.played_on, row_number() over (order by s.ord) i
      from public.form_series() s where s.player_id = p_player and s.f is not null
  ), fd as (select fs.*, lag(fs.v) over (order by fs.i) pv from fs
  ), fl as (
    select 'up' k, i from fd where v > pv
    union all select 'down', i from fd where v < pv
    union all select 'h85', i from fd where v >= 85
    union all select 'l25', i from fd where v < 25
    union all select 'h65', i from fd where v >= 65
    union all select 'l35', i from fd where v < 35
  ), frun as (
    select z.k, max(z.n) best
      from (select y.k, count(*) n from (select fl.k, fl.i - row_number() over (partition by fl.k order by fl.i) g from fl) y
             group by y.k, y.g) z
     group by z.k
  ), sw as materialized (select s.id, s.lo, s.hi from public.season_windows() s
  ), fsw as materialized (select fs.*, sw.id sid from fs join sw on fs.played_on >= sw.lo and fs.played_on < sw.hi
  ), frm as (
    select
      coalesce(max(v), 0) mx, coalesce(min(v), 100) mn,
      exists (select 1 from fs a join fs b on b.ord > a.ord and b.ord - a.ord <= 10 where a.v < 15 and b.v > 85) resu,
      exists (select 1 from fs a join fs b on b.ord > a.ord and b.ord - a.ord <= 10 where a.v > 85 and b.v < 15) villano,
      exists (select 1 from fs b where b.ord > 20 and b.v > (select max(a.v) from fs a where a.ord < b.ord)) mejor,
      exists (select 1 from fsw a join fsw b on b.sid = a.sid and b.ord > a.ord and b.v - a.v >= 25
               where exists (select 1 from fsw c join fsw d on d.sid = c.sid and d.ord > c.ord and c.v - d.v >= 25
                              where c.sid = a.sid)) termo
      from fs
  ), fr as (
    select coalesce((select best from frun where frun.k = 'up'), 0) up,
           coalesce((select best from frun where frun.k = 'down'), 0) down,
           coalesce((select best from frun where frun.k = 'h85'), 0) h85,
           coalesce((select best from frun where frun.k = 'l25'), 0) l25,
           coalesce((select best from frun where frun.k = 'h65'), 0) h65,
           coalesce((select best from frun where frun.k = 'l35'), 0) l35
  ), rb as materialized (select c.j from public.records_cache c where c.id = 1
  ), rh as (
    -- Negativos = lib/records.ts (nota_min, chapas_neg, nvp_total, rachas malas y caídas/mínimos de mercado).
    select distinct e->>'key' k,
           e->>'key' in ('nota_min', 'chapas_neg', 'nvp_total', 'racha_nota_baja', 'racha_nvp', 'mercado_min',
                         'mercado_caida', 'mercado_caida_sport') neg
      from rb cross join lateral jsonb_array_elements(rb.j) e cross join lateral jsonb_array_elements(e->'holders') h
     where h->>'player_id' = p_player::text
  ), rec as (
    select count(*) n, count(*) filter (where not neg) pos, count(*) filter (where neg) neg from rh
  )
  select v.k, coalesce(v.ok, false)
    from ret, frm, fr, rec cross join lateral (values
      ('gladiador', ret.dis >= 1), ('espartaco', ret.wins >= 1), ('maximo_decimo_meridio', ret.wins >= 10),
      ('invicto_retos', ret.rw >= 5), ('saco_retos', ret.rl >= 5), ('tu_padre', ret.wr >= 3),
      ('paternidad_confirmada', ret.wr >= 5), ('complejo_inferioridad', ret.lr >= 5), ('el_cobarde', ret.rej_given >= 10),
      ('nadie_me_quiere', ret.rej_got >= 10), ('el_pacificador', ret.draws >= 5), ('el_atracador', ret.net >= 50),
      ('la_ruina', ret.net <= -50), ('coleccionista_retos', ret.colec), ('la_venganza', ret.venganza),
      ('esta_pasando', frm.mx >= 75), ('modo_dios', frm.mx >= 85), ('forma_elegido', frm.mx >= 95),
      ('perfeccion_forma', frm.mx >= 100), ('codigo_rojo', frm.mn < 25), ('desahuciado', frm.mn < 15),
      ('ultimo_aliento', frm.mn < 5), ('resurreccion_divina', frm.resu), ('heroe_villano', frm.villano),
      ('ave_fenix', fr.up >= 5), ('titanic', fr.down >= 5), ('fuego_eterno', fr.h85 >= 10), ('edad_hielo', fr.l25 >= 10),
      ('incombustible', fr.h65 >= 20), ('cuesta_abajo', fr.l35 >= 10), ('mi_mejor_version', frm.mejor),
      ('termometro_roto', frm.termo),
      ('hombre_record', rec.n >= 5), ('dueno_historia', rec.n >= 10), ('orgullo_libros', rec.pos >= 5),
      ('verguenza_libros', rec.neg >= 5), ('jekyll_libros', rec.pos >= 3 and rec.neg >= 3)) v(k, ok)
$$;
revoke all on function public.trophy_status_a8(uuid) from public, anon, authenticated;

-- Interna (sin grant): v4 (0103, no se reescribe) + ramas A8.
create function public.trophy_status_v5(p_player uuid)
returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  select v.key, v.ok from public.trophy_status_v4(p_player) v
  union all
  select a.key, a.ok from public.trophy_status_a8(p_player) a
$$;
revoke all on function public.trophy_status_v5(uuid) from public, anon, authenticated;

-- = my_trophies de 0103 llamando a v5; Colón excluye además los 5 de récords y perfeccion_forma.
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
  -- 0107: v5 = v4 (0103) + A8.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v5(v_me) v where v.ok), '{}');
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
                  where not t.honorary and not t.negative
                    and t.key not in ('cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno',
                                      'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros',
                                      'perfeccion_forma')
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

-- Backfill: concede los trofeos NUEVOS (sort >= 250) ya cumplidos con seen = true (sin sobres en cascada), en sesión
-- simulada (records_book exige miembro; caché refrescado una vez). cristobal_colon se ajusta en su próximo my_trophies.
do $$
declare
  r record;
  v_uid uuid;
begin
  select p.user_id into v_uid from public.players p
   where p.active and not p.pending and p.user_id is not null order by p.is_admin desc, p.id limit 1;
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  perform public.records_cache_refresh();
  for r in select p.id, p.user_id from public.players p where p.active and not p.pending and p.user_id is not null loop
    perform set_config('request.jwt.claims', json_build_object('sub', r.user_id, 'role', 'authenticated')::text, true);
    insert into public.player_trophies (player_id, trophy_key, seen)
    select r.id, v.key, true
      from public.trophy_status_a8(r.id) v join public.trophies t on t.key = v.key
     where v.ok and t.sort >= 250
    on conflict do nothing;
  end loop;
  perform set_config('request.jwt.claims', '{}', true);
end $$;
