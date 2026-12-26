-- 0154: rareza, modo, escala, grados y obtenciones de trofeos (S19) + ganchos de las fases siguientes.
-- Quién tiene qué trofeo no cambia. Sin dinero, votos ni excepciones de anonimato nuevas.

-- 1. Catálogo. Sin valor por defecto a propósito en las cuatro primeras: un trofeo nuevo sin clasificar no entra.
alter table public.trophies
  add column rarity text check (rarity in ('common', 'uncommon', 'rare', 'epic', 'legendary')),
  add column mode text check (mode in ('unique', 'event', 'period', 'accum')),
  add column scale text check (scale in ('mf', 'f', 'i', 'x', 't', 'c')),
  add column xp_policy text check (xp_policy in ('ELIGIBLE', 'PROGRESSION_ZERO', 'UNSPORTING_ZERO', 'VOTING_MANIPULATION_ZERO',
                                                 'DUPLICATE_ZERO', 'CIRCULAR_ZERO', 'UNVERIFIED_ZERO')),
  add column private boolean not null default false,
  add column colon boolean not null default true;

update public.trophies t set mode = v.mode, scale = v.scale, rarity = v.rarity
  from (values
    ('unique', null, 'common', 'debutante mvp_1 vaya_dia_1 madera_futbolista licencia_para_jugar primer_paso gladiador espartaco humo_primera contrato_primero contrato_negociador'),
    ('unique', null, 'uncommon', 'diana panini nino_de_oro reciclable otra_epoca agente_expediente primera_alfombra primer_mes_verguenza enemigo_rutina'),
    ('unique', null, 'rare', 'saco_boxeo chupapollas caza_tesoros funcionario_futbol el_antiheroe romeo_julieta tom_jerry el_solitario coleccionista_compulsivo promesa_incumplida agente_007 ethan_hunt infiltrado primer_mes_gloria coleccionista_calendarios paternidad_confirmada el_atracador la_ruina coleccionista_retos mi_mejor_version justicia_poetica obj_sin_miedo agente_camaleon'),
    ('unique', null, 'epic', 'francesco socio_fundador relaciones_publicas triangulo_amoroso el_mediador mision_imposible agente_profesional agente_todoterreno coleccionista_estatuillas obj_legendario currante dueno_calendario trimestre_terror hombre_record orgullo_libros verguenza_libros jekyll_libros humo_nostradamus'),
    ('unique', null, 'legendary', 'cristobal_colon carton_a_galactico carta_galactica hombre_perfecto icono_club dinastia renacimiento decadencia amado_odiado perfeccionista trimestre_perfecto dueno_historia verdugo contrato_coleccion contrato_abismo obj_galactico'),
    ('period', 'i', 'rare', 'acaparador_mensual'),
    ('period', 't', 'common', 'fijo_5 amigos_bronco'),
    ('period', 't', 'uncommon', 'fijo_10 mis_amigos metepatas deja_intentarlo puchimbol t_rex el_pupas sinverguenza willy_fog mejor_amigo juan_palomo nuevo_messi black_friday producto_descatalogado el_bitcoin lehman_brothers el_enchufado veto_presidencial turista_deportivo pepe el_abogado amor_no_correspondido vendedor_humo contrato_expediente'),
    ('period', 't', 'rare', 'fijo_20 notable mvp_3 rey_tangana pep_guardiola juanma_miranda pitichi pablo_alfaro jirafa metela_tu vaya_dia_3 omnipresente tu_quien_eres la_12 triple_20 salmonete juninho estatua enemigo_casa el_balon_es_mio ong_futbolistica clausula_antijeques todo_a_cien wallapop activo_toxico el_cholo amiguismo_institucional coleccionista_cromos james_bond el_multiverso objetivo_cumplido agente_desautorizado hombre_palabra repite_curso alumno_aventajado ultimo_suspiro deberes_verano propositos_ano_nuevo termometro_roto humo_industrial contrato_segunda contrato_ascensor'),
    ('period', 't', 'epic', 'goat el_elegido fichaje_del_siglo florentino_perez la_gran_estafa el_nino_perfecto ancelotti matrimonio_perfecto club_27 rey_vestuario oveja_negra su_majestad los_elegidos noche_gloria noche_pesadilla matricula_honor remontada_academica mesias_navidad grinch dos_caras_mes humo_oraculo prensa_estrella contrato_blindado contrato_franquicia contrato_despacho'),
    ('period', 't', 'legendary', 'album_panini el_calvario album_completo alfombra_mia acaparador_gala triplete antitriplete contra_pronostico contrato_patrimonio contrato_resurreccion'),
    ('period', 'x', 'epic', 'cambio_turno despido_improcedente mes_maldito'),
    ('period', 'x', 'legendary', 'mes_perfecto'),
    ('event', 'f', 'common', 'torpe sergio_ramos nueve_mm pillo mal_dia'),
    ('event', 'f', 'uncommon', 'humo_calculadora'),
    ('event', 'i', 'common', 'humo_silencio'),
    ('event', 'i', 'uncommon', 'rajado bocas rompepiernas nirafa francotirador impecable capucha_al_bus arbol_de_navidad hijo_prodigo el_7_1 esta_pasando codigo_rojo humo_promesas humo_discurso'),
    ('event', 'i', 'rare', 'hat_trick el_cartero paquete_con_suerte montana_rusa el_incomprendido jekyll_hyde expediente_x el_experimento mano_de_dios cajero_automatico el_innombrable viral modo_dios desahuciado humo_bola humo_resurreccion humo_personalidad'),
    ('event', 'x', 'rare', 'doble_personalidad flor_de_un_dia neuer_mercadillo servicio_comunitario humo_globo humo_bano'),
    ('event', 'x', 'epic', 'puskas rogerio_ceni la_manita el_mesias persona_non_grata el_resucitado vestuario_contigo haz_las_maletas mejor_desde_grada san_iker seis_seis_seis numero_bestia santisima_trinidad circulo_de_la_vida operacion_rescate la_venganza forma_elegido ultimo_aliento heroe_villano humo_bocas'),
    ('event', 'x', 'legendary', 'el_pueblo_ha_hablado neo perfeccion_forma resurreccion_divina'),
    ('accum', 'f', 'uncommon', 'racha_7 constante jugador_de_temporada contrato_estable'),
    ('accum', 'i', 'uncommon', 'mala_epoca se_busca_delantero eterno_suplente mortadelo filemon el_tertuliano sin_comentarios censurado saco_retos tu_padre complejo_inferioridad el_cobarde nadie_me_quiere titanic humo_perfil_bajo humo_mercadillo humo_archivo prensa_rosa prensa_mala prensa_protegido mucho_ruido'),
    ('accum', 'i', 'rare', 'hermanos_otra_madre queso_suizo punteria_feria sturridge dali terminator oliver_y_benji tieso cerilla flan cristiano_ronaldo mesut_ozil hombre_orquesta guatemala_guatepeor forrest_gump el_encantador_de_serpientes el_espantapajaros pinocho muralla_china payaso_de_la_clase sospechoso_habitual coleccionista_desgracias nino_mimado gary_neville ciudadano_ejemplar agente_perfecto la_tia agente_millonario portadista bufon_mediatico coleccionista_excusas rehabilitado maximo_decimo_meridio invicto_retos el_pacificador ave_fenix cuesta_abajo humo_realista humo_vendedor humo_pinocho prensa_momento prensa_mourinho sin_miedo_exito cobrador_frac hacienda_me_persigue john_wick contrato_intocable contra_viento especialista_redencion'),
    ('accum', 'x', 'epic', 'casillas encefalograma_plano palabra_honor promesas_electorales empleado_mes funcionario_fracaso decepcion_permanente edad_hielo incombustible'),
    ('accum', 'x', 'legendary', 'agente_elegido revelacion_permanente fuego_eterno')
  ) v(mode, scale, rarity, keys)
 where t.key = any (string_to_array(v.keys, ' '));

-- Las excepciones mandan sobre «negativo = 0 XP».
update public.trophies set
  xp_policy = case
    when key = any (string_to_array('debutante mvp_1 nueve_mm licencia_para_jugar agente_007 ethan_hunt los_elegidos icono_club primer_paso hombre_palabra obj_legendario primer_mes_gloria gladiador espartaco humo_primera', ' ')) then 'DUPLICATE_ZERO'
    when key = any (string_to_array('saco_boxeo diana chupapollas impecable el_incomprendido viral', ' ')) then 'VOTING_MANIPULATION_ZERO'
    when key = any (string_to_array('caza_tesoros cristobal_colon el_antiheroe', ' ')) then 'CIRCULAR_ZERO'
    when key = any (string_to_array('francesco mejor_desde_grada james_bond santisima_trinidad humo_perfil_bajo humo_resurreccion humo_personalidad humo_globo', ' ')) then 'UNSPORTING_ZERO'
    when key = any (string_to_array('willy_fog hijo_prodigo el_tertuliano prensa_mourinho sin_miedo_exito contrato_primero contrato_negociador contrato_blindado', ' ')) then 'UNVERIFIED_ZERO'
    when negative then 'UNSPORTING_ZERO'
    else 'ELIGIBLE' end,
  -- Nunca se enseñan a otros jugadores.
  private = key = any (string_to_array('saco_boxeo diana chupapollas el_pupas willy_fog el_cobarde nadie_me_quiere sin_miedo_exito sin_comentarios censurado obj_galactico obj_sin_miedo', ' ')),
  -- Los que my_trophies excluía a mano de Cristóbal Colón (0103, 0107, 0110, 0119, 0131, 0134). Honoríficos y negativos quedan fuera por su columna.
  colon = key <> all (array['cristobal_colon', 'el_antiheroe', 'resurreccion_divina', 'dos_caras_mes', 'amado_odiado', 'renacimiento', 'cambio_turno',
                            'hombre_record', 'dueno_historia', 'orgullo_libros', 'verguenza_libros', 'jekyll_libros', 'perfeccion_forma',
                            'humo_resurreccion', 'humo_personalidad', 'humo_globo', 'humo_perfil_bajo',
                            'john_wick', 'justicia_poetica', 'contrato_segunda', 'contrato_resurreccion',
                            'contrato_ascensor', 'contrato_despacho', 'contrato_abismo', 'contra_viento'])
 where key is not null;

alter table public.trophies
  alter column rarity set not null,
  alter column mode set not null,
  alter column xp_policy set not null,
  add constraint trophies_scale_mode check ((scale is null) = (mode = 'unique'));

-- 2. Escalas y grados (0 = sin grado, 1 Madera ... 6 Diamante). Umbrales repetidos en lib/trophy-grades.ts: cambiarlos a la vez.
create function public.trophy_thresholds(p_scale text) returns int[]
language sql immutable security definer set search_path = '' as $$
  select case p_scale
    when 'mf' then array[1, 5, 10, 25, 50, 100]
    when 'f' then array[1, 3, 5, 10, 20, 40]
    when 'i' then array[1, 2, 4, 7, 12, 20]
    when 'x' then array[1, 2, 3, 5, 7, 10]
    when 't' then array[1, 2, 3, 5, 7, 10]
    when 'c' then array[1, 2, 4, 10, 20, 40]
  end
$$;

create function public.trophy_grade(p_n int, p_scale text) returns int
language sql immutable security definer set search_path = '' as $$
  select count(*)::int from unnest(public.trophy_thresholds(p_scale)) u where p_n >= u
$$;

create function public.rarity_xp(p_rarity text) returns int
language sql immutable security definer set search_path = '' as $$
  select case p_rarity when 'common' then 25 when 'uncommon' then 50 when 'rare' then 100 when 'epic' then 250 when 'legendary' then 500 end
$$;

-- XP ACUMULADA hasta el grado, redondeada (mitades hacia arriba): cada ascenso vale la diferencia de dos acumulados.
create function public.grade_xp(p_base int, p_grade int) returns int
language sql immutable security definer set search_path = '' as $$
  select (p_base * (array[0, 100, 125, 175, 250, 350, 500])[p_grade + 1] + 50) / 100
$$;

-- 3. Obtenciones. Anular nunca borra. occ_key: 'u' único, 'y2026' año natural, 's1' temporada, 'm2026-12' mes,
-- '<partido>' o '<partido>:<n>' suceso, 'b<n>' bloque, 'legacy' = solo consta el desbloqueo.
create table public.trophy_occurrences (
  player_id uuid not null references public.players on delete cascade,
  trophy_key text not null references public.trophies,
  occ_key text not null,
  match_id uuid references public.matches on delete set null,
  season_id smallint,
  effective_on date, -- null = no consta
  certified_at timestamptz not null default now(),
  voided_at timestamptz,
  primary key (player_id, trophy_key, occ_key)
);
alter table public.trophy_occurrences enable row level security;
revoke all on public.trophy_occurrences from public, anon, authenticated;

create table public.player_progress (
  player_id uuid primary key references public.players on delete cascade,
  trophies_at timestamptz, -- última sincronización de obtenciones (la fija el cron)
  seen_xp int,
  frame text,
  background text,
  title text
);
alter table public.player_progress enable row level security;
revoke all on public.player_progress from public, anon, authenticated;

alter table public.player_trophies add column seen_grade smallint not null default 0;

-- Hitos derivados: la obtención vigente que alcanza cada umbral (únicos: grado 0, n 1).
create function public.trophy_milestones()
returns table (player_id uuid, trophy_key text, grade int, n int, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select o.player_id, o.trophy_key, coalesce(g.grade, 0)::int, o.rn::int, o.match_id, o.season_id, o.effective_on
    from (select x.*, t.mode, t.scale,
                 row_number() over (partition by x.player_id, x.trophy_key order by x.effective_on nulls first, x.occ_key) rn
            from public.trophy_occurrences x join public.trophies t on t.key = x.trophy_key
           where x.voided_at is null) o
    left join lateral unnest(public.trophy_thresholds(o.scale)) with ordinality g(need, grade) on g.need = o.rn
   where g.grade is not null or (o.mode = 'unique' and o.rn = 1)
$$;

-- 4. Ganchos vacíos: cada fase posterior redefine SOLO el suyo.
create function public.trophy_status_xp(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select null::text, null::boolean where false $$;
create function public.trophy_status_adn(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select null::text, null::boolean where false $$;
create function public.trophy_status_rajadas(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select null::text, null::boolean where false $$;
create function public.trophy_status_votos(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$ select null::text, null::boolean where false $$;

-- p_player null = todos.
create function public.trophy_occ_a(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select null::uuid, null::text, null::text, null::uuid, null::smallint, null::date where false $$;
create function public.trophy_occ_b(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select null::uuid, null::text, null::text, null::uuid, null::smallint, null::date where false $$;
create function public.trophy_occ_rajadas(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select null::uuid, null::text, null::text, null::uuid, null::smallint, null::date where false $$;
create function public.trophy_occ_votos(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = '' as $$
  select null::uuid, null::text, null::text, null::uuid, null::smallint, null::date where false $$;

-- 5. Conceder y retirar: = my_trophies de 0134 con p_player, los ganchos y Colón desde trophies.colon.
-- La sesión debe ser de un miembro (results_visible lo exige), no hace falta que sea la de p_player.
create function public.trophy_grant(p_player uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_ok text[];
  v_meta constant text[] := array['caza_tesoros', 'cristobal_colon', 'el_antiheroe'];
  v_meta_ok text[] := '{}';
  v_n int;
begin
  -- Sin sesión de miembro todo saldría a false y se retirarían los revocables.
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('trophy_grant:' || p_player, 0));
  select coalesce(array_agg(distinct ts.key), '{}') into v_ok
    from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
         lateral public.trophy_status(p_player, yr.y) ts
   where ts.ok;
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v2(p_player) v where v.ok), '{}');
  -- 0119: v5 = v4 (0103) + A8 + Humómetro + prensa.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_v5(p_player) v where v.ok), '{}');
  -- 0131: retos, contrato y objetivos v2.
  v_ok := v_ok || coalesce((select array_agg(v.key) from public.trophy_status_extra(p_player) v where v.ok), '{}');
  -- 0154: ganchos.
  v_ok := v_ok || coalesce((select array_agg(v.key) from (
                              select * from public.trophy_status_xp(p_player)
                              union all select * from public.trophy_status_adn(p_player)
                              union all select * from public.trophy_status_rajadas(p_player)
                              union all select * from public.trophy_status_votos(p_player)) v where v.ok), '{}');
  v_ok := v_ok || coalesce((select array_agg(distinct h.trophy_key) from public.honorary_trophies h
                             where h.player_id = p_player), '{}');
  insert into public.player_trophies (player_id, trophy_key)
  select p_player, k from unnest(v_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   using public.trophies t
   where pt.player_id = p_player and t.key = pt.trophy_key and t.revocable
     and not (pt.trophy_key = any (v_ok)) and not (pt.trophy_key = any (v_meta));
  -- Meta: se calculan sobre los demás trofeos ya concedidos.
  select count(*) into v_n from public.player_trophies pt
   where pt.player_id = p_player and not (pt.trophy_key = any (v_meta));
  if v_n >= 25 then v_meta_ok := array['caza_tesoros']; end if;
  if (select count(*) from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
       where pt.player_id = p_player and t.negative) >= 10 then
    v_meta_ok := v_meta_ok || array['el_antiheroe'];
  end if;
  -- Sin honoríficos ni negativos (decisión del dueño) ni los marcados colon = false.
  if not exists (select 1 from public.trophies t
                  where not t.honorary and not t.negative and t.colon
                    and not (t.key = any (v_meta_ok))
                    and not exists (select 1 from public.player_trophies pt
                                     where pt.player_id = p_player and pt.trophy_key = t.key
                                       and not (pt.trophy_key = any (v_meta)))) then
    v_meta_ok := v_meta_ok || array['cristobal_colon'];
  end if;
  insert into public.player_trophies (player_id, trophy_key)
  select p_player, k from unnest(v_meta_ok) k
  on conflict do nothing;
  delete from public.player_trophies pt
   where pt.player_id = p_player and pt.trophy_key = any (v_meta) and not (pt.trophy_key = any (v_meta_ok));
end $$;

-- 6. Reconciliar las obtenciones de un jugador (idempotente). Genérico = period con sort <= 155; el resto, de los ganchos.
create function public.trophies_sync(p_player uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_season constant smallint := (select id from public.current_season());
  -- trophy_status: se deciden al acabar la temporada, no por año natural.
  v_closers constant text[] := array['goat', 'el_elegido', 'omnipresente', 'tu_quien_eres', 'la_12'];
  -- trophy_status_v2: las únicas que miran solo la temporada actual (0109).
  v_windowed constant text[] := array['nuevo_messi', 'clausula_antijeques', 'fichaje_del_siglo', 'black_friday', 'todo_a_cien',
                                      'producto_descatalogado', 'wallapop', 'activo_toxico', 'el_bitcoin', 'lehman_brothers',
                                      'florentino_perez', 'la_gran_estafa', 'club_27'];
begin
  perform public.trophy_grant(p_player);
  with ys as materialized (
    select ts.key, yr.y
      from (select distinct extract(year from m.played_on)::int y from public.matches m) yr,
           lateral public.trophy_status(p_player, yr.y) ts
      join public.trophies t on t.key = ts.key and t.mode = 'period'
     where ts.ok
  ), past as materialized ( -- temporadas anteriores: ya no se pueden recalcular, no se anulan
    select o.trophy_key, o.occ_key
      from public.trophy_occurrences o join public.trophies t on t.key = o.trophy_key
     where o.player_id = p_player and o.voided_at is null and t.mode = 'period' and t.sort <= 155
       and o.occ_key like 's%' and o.season_id is distinct from v_season
  ), ses as (
    -- shortcut: salvo las de mercado, estas reglas cuentan TODAS las temporadas, así que solo dan una obtención en
    -- total; quitar el límite cuando trophy_status(_v2) las acote a la temporada (antes de empezar la 2.ª).
    select q.key
      from (select ys.key from ys where ys.key = any (v_closers)
            union
            select v.key from public.trophy_status_v2(p_player) v join public.trophies t on t.key = v.key and t.mode = 'period'
             where v.ok) q
     where v_season is not null
       and (q.key = any (v_windowed) or not exists (select 1 from past where past.trophy_key = q.key))
  ), real as materialized (
    select distinct on (q.trophy_key, q.occ_key) q.*
      from (
        select pt.trophy_key, 'u' occ_key, null::uuid match_id, null::smallint season_id, null::date effective_on
          from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
         where pt.player_id = p_player and t.mode = 'unique'
        union all select ys.key, 'y' || ys.y, null, null, null from ys where ys.key <> all (v_closers)
        union all select ses.key, 's' || v_season, null, v_season, null from ses
        union all select a.trophy_key, a.occ_key, a.match_id, a.season_id, a.effective_on from public.trophy_occ_a(p_player) a
        union all select b.trophy_key, b.occ_key, b.match_id, b.season_id, b.effective_on from public.trophy_occ_b(p_player) b
        union all select r.trophy_key, r.occ_key, r.match_id, r.season_id, r.effective_on from public.trophy_occ_rajadas(p_player) r
        union all select v.trophy_key, v.occ_key, v.match_id, v.season_id, v.effective_on from public.trophy_occ_votos(p_player) v) q
     order by q.trophy_key, q.occ_key
  ), expected as materialized (
    select * from real
    union all -- poseído sin ninguna obtención conocida
    select pt.trophy_key, 'legacy', null, null, null
      from public.player_trophies pt join public.trophies t on t.key = pt.trophy_key
     where pt.player_id = p_player and t.mode <> 'unique'
       and not exists (select 1 from real where real.trophy_key = pt.trophy_key)
       and not exists (select 1 from past where past.trophy_key = pt.trophy_key)
  ), up as (
    insert into public.trophy_occurrences as o (player_id, trophy_key, occ_key, match_id, season_id, effective_on)
    select p_player, e.trophy_key, e.occ_key, e.match_id, e.season_id, e.effective_on from expected e
    on conflict (player_id, trophy_key, occ_key) do update
      set match_id = excluded.match_id, season_id = excluded.season_id, effective_on = excluded.effective_on, voided_at = null
      where (o.match_id, o.season_id, o.effective_on, o.voided_at)
            is distinct from (excluded.match_id, excluded.season_id, excluded.effective_on, null::timestamptz)
  )
  update public.trophy_occurrences o set voided_at = now()
   where o.player_id = p_player and o.voided_at is null
     and not exists (select 1 from expected e where e.trophy_key = o.trophy_key and e.occ_key = o.occ_key)
     and not exists (select 1 from past p where p.trophy_key = o.trophy_key and p.occ_key = o.occ_key);
end $$;

-- 7. my_trophies: = 0134, con la concesión en trophy_grant y rareza, modo, grado y progreso al final.
drop function public.my_trophies(int);
create function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz,
               rarity text, mode text, grade int, n int, next_at int)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  -- 0107: caché de records_book (trofeos de récords). Un fallo no tumba el resto de trofeos.
  begin
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning 'my_trophies records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  perform public.trophy_grant(v_me);
  return query
  -- Secreto no conseguido: sin key real, nombre, emoji, regla ni modo. Bloqueado: grado y n 0, sin próximo umbral.
  select case when x.hidden then 'secreto_' || x.sort else x.key end,
         case when x.hidden then 'Trofeo secreto' else x.label end,
         case when x.hidden then '❓' else x.emoji end,
         case when x.hidden then '' else x.descripcion end,
         x.at, x.rarity, case when x.hidden then null else x.mode end,
         g.grade, x.got,
         case when x.at is not null then (public.trophy_thresholds(x.scale))[g.grade + 1] end
    from (
      select t.key, t.label, t.emoji, t.descripcion, t.sort, t.rarity, t.mode, t.scale, u.at,
             t.secret and pt.unlocked_at is null hidden,
             -- Sin obtenciones sincronizadas todavía cuenta la del propio desbloqueo.
             case when u.at is null then 0 else greatest(1, coalesce(o.c, 0)) end got
        from public.trophies t
        left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
        left join (select y.trophy_key, count(*)::int c from public.trophy_occurrences y
                    where y.player_id = v_me and y.voided_at is null group by y.trophy_key) o on o.trophy_key = t.key
        -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
        cross join lateral (select case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                                               where r.target_id = v_me and r.avg_score < 0)
                                        then null else pt.unlocked_at end at) u) x
    cross join lateral (select public.trophy_grade(x.got, x.scale) grade) g
   order by x.sort;
end $$;

-- 8. Permisos: todo interno salvo my_trophies.
revoke all on function public.trophy_thresholds(text), public.trophy_grade(int, text), public.rarity_xp(text), public.grade_xp(int, int),
  public.trophy_milestones(), public.trophy_status_xp(uuid), public.trophy_status_adn(uuid), public.trophy_status_rajadas(uuid),
  public.trophy_status_votos(uuid), public.trophy_occ_a(uuid), public.trophy_occ_b(uuid), public.trophy_occ_rajadas(uuid),
  public.trophy_occ_votos(uuid), public.trophy_grant(uuid), public.trophies_sync(uuid), public.my_trophies(int)
  from public, anon, authenticated;
grant execute on function public.my_trophies(int) to authenticated;
