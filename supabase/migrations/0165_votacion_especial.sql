-- 0165 (v1.0.65): trofeos especiales de votación (spec 21), 4 familias.
-- SIN excepción de anonimato nueva: los gana quien RECIBE la nota, nunca quien vota (no se sabe). Función pura de las
-- notas que match_all_ratings (0085) ya enseña a cualquier miembro. Sin XP ni euros.
-- Fuera: «Estás para hablar» (cruza votante, objetivo y chapa) y todo lo que exija saber quién votó.

-- 1. Catálogo: secretos, fuera de Cristóbal Colón.
insert into public.trophies (key, label, emoji, descripcion, sort, rarity, season, revocable, secret, negative, mode, scale, xp_policy, colon)
select v.key, v.label, v.emoji, v.descripcion, v.sort, v.rarity, false, false, true, false, v.mode, v.scale, 'VOTING_MANIPULATION_ZERO', false
  from (values
    ('vot_baja', 'Era de esperar', '😒', 'Recibir una nota de 3 o menos en un partido con al menos 6 notas.', 429, 'common', 'event', 'mf'),
    ('vot_alta', '¿Cuánto le has pagado?', '🤑', 'Recibir una nota de 9 o más, al menos 3 puntos por encima de la media de las demás (mínimo 6 notas).', 430, 'epic', 'event', 'x'),
    ('vot_otro_partido', '¿Tú qué partido has visto?', '📺', 'Recibir una nota a 4 puntos o más de la media de las demás (mínimo 6 notas).', 431, 'uncommon', 'period', 'f'),
    ('vot_consenso', 'La voz del pueblo', '🪧', 'Que tus notas coincidan en 5 partidos (mínimo 6 notas). Cada partido con opiniones divididas resta uno.', 432, 'rare', 'accum', 'f')
  ) v(key, label, emoji, descripcion, sort, rarity, mode, scale);

-- 2. Obtenciones. Necesita sesión de miembro (como trophy_occ_a). Única lectura de ratings: agregada por objetivo y
-- partido, votación cerrada y >= 6 notas (5 ajenas). El contador de «La voz del pueblo» ni se guarda ni sale.
create or replace function public.trophy_occ_votos(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = ''
set enable_nestloop = off as $$
  with recursive r as (
    select x.target_id pid, x.match_id mid, x.score s, count(*) over w n, sum(x.score) over w tot
      from public.ratings x join public.visible_match_ids() v(id) on v.id = x.match_id
     where x.kind = 'player' and (p_player is null or x.target_id = p_player)
    window w as (partition by x.match_id, x.target_id)
  ), g as (
    -- s*n - tot = (nota - media ajena) * (n - 1): se compara multiplicado para no dividir ni redondear.
    select r.pid, r.mid, min(r.s) <= 3 low,
           bool_or(r.s >= 9 and r.s * r.n - r.tot >= 3 * (r.n - 1)) high,
           bool_or(abs(r.s * r.n - r.tot) >= 4 * (r.n - 1)) far,
           sum(abs(r.s * r.n - r.tot)) <= 0.75 * r.n * (r.n - 1)
             and count(*) filter (where abs(r.s * r.n - r.tot) <= r.n - 1) >= 0.8 * r.n agree
      from r where r.n >= 6 group by r.pid, r.mid, r.n
  ), q as materialized (
    -- Por orden de cierre: un partido que cierra tarde se añade al final y no deshace lo ya certificado.
    select g.*, w.id sid, m.played_on d,
           row_number() over (partition by g.pid order by m.voting_closes_at, m.played_on, m.jornada nulls last, m.id) i
      from g join public.matches m on m.id = g.mid and not m.cancelled
      left join public.season_windows() w on m.played_on >= w.lo and m.played_on < w.hi
  ), run as (
    -- Contador 0-5; 5 certifica y cuenta como 0 en el siguiente. Un partido no evaluable no está en q.
    select distinct q.pid, 0::bigint i, 0 c from q
    union all
    select q.pid, q.i, case when q.agree then run.c % 5 + 1 else greatest(run.c % 5 - 1, 0) end
      from run join q on q.pid = run.pid and q.i = run.i + 1
  )
  select q.pid, v.k, q.mid::text, q.mid, q.sid::smallint, q.d
    from q cross join lateral (values ('vot_baja', q.low), ('vot_alta', q.high), ('vot_otro_partido', q.far)) v(k, ok)
   where v.ok
  union all
  select q.pid, 'vot_consenso', 'b' || row_number() over (partition by q.pid order by q.i), q.mid, q.sid::smallint, q.d
    from run join q on q.pid = run.pid and q.i = run.i
   where run.c = 5
$$;

create or replace function public.trophy_status_votos(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  select distinct o.trophy_key, true from public.trophy_occ_votos(p_player) o
$$;

revoke all on function public.trophy_occ_votos(uuid), public.trophy_status_votos(uuid) from public, anon, authenticated;

-- 3. Backfill: trofeos vistos (también su grado) y fechados en el primer partido de la temporada, sin avisos ni noticias.
set local statement_timeout = 0;
do $$
declare
  v_admin uuid;
  v_first timestamptz;
begin
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);
  select min(m.played_on)::timestamp at time zone 'Europe/Madrid' into v_first
    from public.matches m cross join public.current_season() s
   where m.published and not m.cancelled and m.played_on >= s.lo and m.played_on < s.hi;
  insert into public.trophy_occurrences (player_id, trophy_key, occ_key, match_id, season_id, effective_on)
  select o.player_id, o.trophy_key, o.occ_key, o.match_id, o.season_id, o.effective_on
    from public.trophy_occ_votos() o join public.players p on p.id = o.player_id and p.active and not p.pending
  on conflict do nothing;
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at, seen_grade)
  select o.player_id, o.trophy_key, true, coalesce(v_first, now()), public.trophy_grade(count(*)::int, t.scale)
    from public.trophy_occurrences o join public.trophies t on t.key = o.trophy_key
   where t.sort between 429 and 432 and o.voided_at is null
   group by o.player_id, o.trophy_key, t.scale
  on conflict do nothing;
  -- Quien llega a 25 trofeos solo por este backfill tampoco recibe el aviso de Caza tesoros (umbral de trophy_grant).
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select pt.player_id, 'caza_tesoros', true, coalesce(v_first, now())
    from public.player_trophies pt
   where pt.trophy_key not in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe')
   group by pt.player_id
  having count(*) >= 25 and bool_or(pt.trophy_key like 'vot\_%')
  on conflict do nothing;
end $$;
