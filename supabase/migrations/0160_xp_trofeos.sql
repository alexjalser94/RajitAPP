-- 0160 (v1.0.60): 19 trofeos de progreso (spec 18 §13) y cosméticos (§10).
-- * Secretos, únicos, 0 XP (PROGRESSION_ZERO), fuera de Cristóbal Colón. No revocables: una vez certificados no se
--   retiran aunque una corrección baje la XP. «Coleccionista de rangos» no existe: es lo mismo que «Ascenso divino».
-- * Los cosméticos se derivan del nivel; en player_progress solo se guarda la elección. Sin XP ni euros.

-- 1. Catálogo.
insert into public.trophies (key, label, emoji, descripcion, sort, rarity, season, revocable, secret, negative, mode, xp_policy, colon)
select v.key, v.label, v.emoji, v.descripcion, v.sort, v.rarity, false, false, true, false, 'unique', 'PROGRESSION_ZERO', false
  from (values
    ('xp_first_step', 'Arrancando motores', '🔑', 'Alcanzar el nivel 5.', 379, 'common'),
    ('xp_not_new', 'Ya no eres nuevo', '🎒', 'Alcanzar el nivel 10.', 380, 'common'),
    ('xp_veteran', 'El veterano', '🎖️', 'Alcanzar el nivel 25.', 381, 'uncommon'),
    ('xp_halfway', 'Medio camino', '🛣️', 'Alcanzar el nivel 50.', 382, 'rare'),
    ('xp_75', 'Aquí vive un enfermo', '🤒', 'Alcanzar el nivel 75.', 383, 'epic'),
    ('xp_100', 'Ascenso divino', '👼', 'Alcanzar el nivel 100.', 384, 'epic'),
    ('xp_p1', 'Primer prestigio', '⭐', 'Alcanzar el prestigio 1.', 385, 'epic'),
    ('xp_p2', 'Segunda juventud', '🌟', 'Alcanzar el prestigio 2.', 386, 'legendary'),
    ('xp_p3', 'Triple vida', '💫', 'Alcanzar el prestigio 3.', 387, 'legendary'),
    ('xp_p5', 'No tienes vida', '🧟', 'Alcanzar el prestigio 5.', 388, 'legendary'),
    ('xp_p10', 'Diez vidas de RajitAPP', '🐈', 'Alcanzar el prestigio 10.', 389, 'legendary'),
    ('xp_speedrun', 'Speedrunner', '⚡', 'Subir 5 niveles en un mes natural.', 390, 'uncommon'),
    ('xp_addict', 'Adicto a RajitAPP', '📱', 'Sumar 5.000 XP en una temporada.', 391, 'rare'),
    ('xp_100k', 'Patrimonio digital', '💾', 'Acumular 100.000 XP.', 392, 'legendary'),
    ('xp_500k', 'Experiencia para aburrir', '🥱', 'Acumular 500.000 XP.', 393, 'legendary'),
    ('xp_intensive', 'Jornada intensiva', '🔥', 'Conseguir 500 XP en una sola jornada.', 394, 'rare'),
    ('xp_worker', 'Pico y pala', '⛏️', 'Acumular 1.000 XP solo por partidos jugados.', 395, 'uncommon'),
    ('xp_voter', 'El rajador comprometido', '🗳️', 'Acumular 2.500 XP por votar.', 396, 'rare'),
    ('xp_multi', 'Multidisciplinar', '🤹', 'Conseguir XP de 10 actividades distintas.', 397, 'rare')
  ) v(key, label, emoji, descripcion, sort, rarity);

-- 2. Gancho de 0154, desde el libro. Niveles: avance lineal a = 99·prestigio + nivel − 1.
create or replace function public.trophy_status_xp(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with x as materialized (
    select e.rule, e.family, e.amount, e.match_id, e.season_id, e.effective_on
      from public.xp_entries e where e.player_id = p_player and e.voided_at is null
  ), t as (
    select coalesce(sum(x.amount), 0)::bigint total,
           coalesce(sum(x.amount) filter (where x.rule = 'xp_play'), 0) play,
           coalesce(sum(x.amount) filter (where x.rule = 'xp_vote'), 0) vote,
           count(distinct x.family) filter (where x.amount > 0) families
      from x
  ), l as (
    select t.*, v.prestige p, 99 * v.prestige + v.level - 1 a
      from t cross join lateral public.xp_level(t.total) v
  ), months as ( -- saldo fechado antes de cada mes y al acabarlo
    select sum(m.xp) over (order by m.month) - m.xp before, sum(m.xp) over (order by m.month) upto
      from (select date_trunc('month', x.effective_on) as month, sum(x.amount) xp
              from x where x.effective_on is not null group by 1) m
  )
  select v.key, v.ok
    from l cross join lateral (values
      -- un prestigio ya pasó por todos los niveles
      ('xp_first_step', l.p >= 1 or l.a >= 4),
      ('xp_not_new', l.p >= 1 or l.a >= 9),
      ('xp_veteran', l.p >= 1 or l.a >= 24),
      ('xp_halfway', l.p >= 1 or l.a >= 49),
      ('xp_75', l.p >= 1 or l.a >= 74),
      ('xp_100', l.p >= 1 or l.a >= 99),
      ('xp_p1', l.p >= 1),
      ('xp_p2', l.p >= 2),
      ('xp_p3', l.p >= 3),
      ('xp_p5', l.p >= 5),
      ('xp_p10', l.p >= 10),
      ('xp_speedrun', exists (select 1 from months m
                                cross join lateral public.xp_level(m.before::bigint) s
                                cross join lateral public.xp_level(m.upto::bigint) f
                               where (99 * f.prestige + f.level) - (99 * s.prestige + s.level) >= 5)),
      ('xp_addict', exists (select 1 from x where x.season_id is not null group by x.season_id having sum(x.amount) >= 5000)),
      ('xp_100k', l.total >= 100000),
      ('xp_500k', l.total >= 500000),
      ('xp_intensive', exists (select 1 from x where x.match_id is not null group by x.match_id having sum(x.amount) >= 500)),
      ('xp_worker', l.play >= 1000),
      ('xp_voter', l.vote >= 2500),
      ('xp_multi', l.families >= 10)
    ) v(key, ok)
$$;

-- 3. Cosméticos. level = nivel más alto alcanzado que lo desbloquea (con prestigio, todos).
create function public.cosmetics()
returns table (id text, kind text, level int, name text)
language sql immutable security definer set search_path = '' as $$
  values
    ('frame_shield', 'frame', 5, 'Escudo de rango'),
    ('frame_green', 'frame', 10, 'Marco verde'),
    ('background_pitch', 'background', 20, 'Césped municipal'),
    ('title_terror', 'title', 30, 'El terror de la municipal'),
    ('title_tercer_tiempo', 'title', 30, 'Leyenda del tercer tiempo'),
    ('title_polideportivo', 'title', 30, 'Crack de polideportivo'),
    ('frame_metal', 'frame', 40, 'Marco metálico'),
    ('frame_gold', 'frame', 50, 'Marco dorado'),
    ('background_gold', 'background', 50, 'Fondo dorado'),
    ('title_special', 'title', 60, 'Edición especial'),
    ('frame_animated', 'frame', 75, 'Marco animado'),
    ('background_exclusive', 'background', 90, 'Fondo exclusivo'),
    ('frame_ascension', 'frame', 100, 'Emblema de ascenso')
$$;

-- Lo desbloqueado por cada jugador (interna).
create function public.cosmetics_unlocked()
returns table (player_id uuid, id text, kind text)
language sql stable security definer set search_path = '' as $$
  select t.player_id, c.id, c.kind
    from public.xp_totals(null) t
    cross join lateral public.xp_level(t.total) l
    join public.cosmetics() c on l.prestige >= 1 or c.level <= l.level
$$;

create function public.my_cosmetics()
returns table (id text, kind text, level int, name text, unlocked boolean, selected boolean)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.level, c.name, u.id is not null,
         u.id is not null and c.id in (coalesce(g.frame, ''), coalesce(g.background, ''), coalesce(g.title, ''))
    from public.cosmetics() c
    left join public.cosmetics_unlocked() u on u.id = c.id and u.player_id = public.me()
    left join public.player_progress g on g.player_id = public.me()
   where public.is_member()
   order by c.level, c.id
$$;

-- null = el predeterminado.
create function public.set_cosmetics(p_frame text default null, p_background text default null, p_title text default null)
returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if exists (select 1 from (values ('frame', p_frame), ('background', p_background), ('title', p_title)) v(kind, id)
              where v.id is not null and not exists (select 1 from public.cosmetics_unlocked() u
                                                      where u.player_id = v_me and u.kind = v.kind and u.id = v.id)) then
    raise exception 'cosmético no disponible' using errcode = '22023';
  end if;
  insert into public.player_progress (player_id, frame, background, title) values (v_me, p_frame, p_background, p_title)
  on conflict (player_id) do update set frame = excluded.frame, background = excluded.background, title = excluded.title;
end $$;

-- Para pintar el de los demás: solo lo elegido que siga desbloqueado.
create function public.player_cosmetics()
returns table (player_id uuid, frame text, background text, title text)
language sql stable security definer set search_path = '' as $$
  select g.player_id,
         max(u.id) filter (where u.id = g.frame), max(u.id) filter (where u.id = g.background),
         max(c.name) filter (where u.id = g.title)
    from public.player_progress g
    join public.cosmetics_unlocked() u on u.player_id = g.player_id and u.id in (g.frame, g.background, g.title)
    join public.cosmetics() c on c.id = u.id
   where public.is_member()
   group by g.player_id
$$;

revoke all on function public.trophy_status_xp(uuid), public.cosmetics(), public.cosmetics_unlocked(), public.my_cosmetics(),
  public.set_cosmetics(text, text, text), public.player_cosmetics() from public, anon, authenticated;
grant execute on function public.my_cosmetics(), public.set_cosmetics(text, text, text), public.player_cosmetics() to authenticated;

-- 4. Backfill desde el libro que dejó 0158: solo añade, ya visto y fechado en el primer partido de la temporada (como
-- 0157). No necesita sesión: ni el gancho ni el libro dependen de quién mira.
set local statement_timeout = 0;
with first as (
  select min(m.played_on)::timestamp at time zone 'Europe/Madrid' at
    from public.matches m cross join public.current_season() s
   where m.published and not m.cancelled and m.played_on >= s.lo and m.played_on < s.hi
), won as (
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select p.id, v.key, true, coalesce(first.at, now())
    from public.players p cross join first cross join lateral public.trophy_status_xp(p.id) v
   where p.active and not p.pending and v.ok
  on conflict do nothing
  returning player_id, trophy_key
)
insert into public.trophy_occurrences (player_id, trophy_key, occ_key)
select won.player_id, won.trophy_key, 'u' from won
on conflict do nothing;
