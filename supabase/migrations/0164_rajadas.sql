-- 0164 (v1.0.64): La sala de rajadas (spec 20): 17 trofeos de comentarios y reacciones.
-- SIN excepción de anonimato nueva: los gana quien RECIBE el comentario, nunca quien lo escribió (no se sabe) ni quien
-- reacciona. Solo recuentos que match_comments / match_results ya enseñan a cualquier miembro. Sin XP ni euros.

-- 1. Catálogo: secretos, fuera de Cristóbal Colón.
insert into public.trophies (key, label, emoji, descripcion, sort, rarity, season, revocable, secret, negative, mode, scale, xp_policy, colon)
select v.key, v.label, v.emoji, v.descripcion, v.sort, v.rarity, false, false, true, false, v.mode, v.scale, 'VOTING_MANIPULATION_ZERO', false
  from (values
    ('raj_risa', 'Tiene su gracia', '😂', 'Un comentario sobre ti recibe al menos 6 risas.', 412, 'common', 'event', 'f'),
    ('raj_comedia', 'El club de la comedia', '🃏', 'Acumular 25 risas en los comentarios sobre ti.', 413, 'uncommon', 'accum', 'c'),
    ('raj_amen', 'Amén, hermano', '🙏', 'Un comentario sobre ti recibe al menos 6 pulgares arriba o aplausos.', 414, 'common', 'event', 'f'),
    ('raj_fuego', 'Arde el vestuario', '🧯', 'Un comentario sobre ti recibe al menos 6 fuegos.', 415, 'uncommon', 'event', 'f'),
    ('raj_unanime', 'Se tenía que decir', '🫡', 'Un comentario sobre ti recibe tantas reacciones positivas como gente fue al partido, menos una como mucho.', 416, 'legendary', 'event', 'x'),
    ('raj_variedad', 'No deja indiferente', '🌈', 'Un comentario sobre ti recibe 4 reacciones distintas.', 417, 'rare', 'event', 'i'),
    ('raj_influencer', 'Influencer municipal', '🤳', 'Acumular 500 reacciones en los comentarios sobre ti.', 418, 'legendary', 'accum', 'x'),
    ('raj_boca', 'En boca de todos', '👄', 'Recibir al menos 8 comentarios en un partido.', 419, 'uncommon', 'period', 'f'),
    ('raj_centro', 'El centro de atención', '🎠', 'Ser el más comentado de un partido, con al menos 3 comentarios.', 420, 'uncommon', 'period', 'f'),
    ('raj_publico', 'Personaje público', '🧑‍🎤', 'Recibir 100 comentarios.', 421, 'rare', 'accum', 'i'),
    ('raj_silencio', 'Silencio administrativo', '🦗', 'Jugar 3 partidos seguidos con al menos 5 notas y ningún comentario.', 422, 'rare', 'accum', 'i'),
    ('raj_estado', 'Tema de Estado', '🏰', 'Ser el más comentado de una temporada, con al menos 10 comentarios.', 423, 'epic', 'period', 't'),
    ('raj_jornada', 'La rajada de la jornada', '💬', 'Protagonizar el comentario con más reacciones de un partido (mínimo 4).', 424, 'uncommon', 'period', 'f'),
    ('raj_pulitzer', 'Premio Pulitzer', '✒️', 'Protagonizar el comentario con más reacciones de un mes (mínimo 6).', 425, 'rare', 'period', 'i'),
    ('raj_hemeroteca', 'Hemeroteca nacional', '🧾', 'Protagonizar el comentario con más reacciones de una temporada (mínimo 6).', 426, 'legendary', 'period', 't'),
    ('raj_doble', 'Doble titular', '👯', 'Protagonizar los dos comentarios con más reacciones de un partido (mínimo 4 cada uno).', 427, 'epic', 'period', 'x'),
    ('raj_viral', 'Contenido viral', '🦠', 'Un comentario sobre ti recibe reacciones equivalentes a más del 80 % de los que fueron al partido.', 428, 'epic', 'event', 'x')
  ) v(key, label, emoji, descripcion, sort, rarity, mode, scale);

-- 2. Recuentos congelados a las 24 h del cierre. SIN texto, quién reacciona, orden de llegada ni recibos.
create table public.comment_awards (
  comment_key uuid primary key references public.ratings(comment_key) on delete cascade,
  match_id uuid not null references public.matches on delete cascade,
  target_id uuid not null references public.players on delete cascade,
  n int not null,
  by_emoji jsonb not null,
  audience int not null, -- cuentas que jugaron, dirigieron o asistieron (nunca recibos)
  backfill boolean not null default false, -- ya pasado de 24 h al migrar: solo cuenta para acumulados
  frozen_at timestamptz not null default now()
);
create index comment_awards_match on public.comment_awards (match_id);
alter table public.comment_awards enable row level security;
revoke all on public.comment_awards from public, anon, authenticated;

-- Gancho del cron (0157). Una vez por comentario; sin sesión de miembro no hay partidos visibles y no hace nada.
create or replace function public.rajadas_freeze() returns void
language sql volatile security definer set search_path = '' as $$
  with m as materialized (
    select x.id from public.matches x join public.visible_match_ids() v(id) on v.id = x.id
     where not x.cancelled and now() >= x.voting_closes_at + interval '24 hours'
  ), aud as (
    select y.match_id, count(*)::int c
      from (select a.match_id, a.player_id from public.attendance a
            union
            select x.id, x.coach_player_id from public.matches x where x.coach_player_id is not null
            union
            select s.match_id, s.player_id from public.match_signups s where s.signup_role = 'spectator' and s.status = 'attended') y
      join m on m.id = y.match_id
      join public.players p on p.id = y.player_id and p.user_id is not null
     group by y.match_id
  ), c as (
    select r.comment_key, r.match_id, r.target_id, nullif(btrim(r.comment), '') is not null has,
           count(*) over (partition by r.match_id, r.target_id) k
      from public.ratings r join m on m.id = r.match_id where r.kind = 'player'
  )
  insert into public.comment_awards (comment_key, match_id, target_id, n, by_emoji, audience)
  select c.comment_key, c.match_id, c.target_id, coalesce(e.n, 0), coalesce(e.j, '{}'), coalesce(aud.c, 0)
    from c left join aud on aud.match_id = c.match_id
    left join lateral (select sum(x.n)::int n, jsonb_object_agg(x.emoji, x.n) j
                         from (select cr.emoji, count(*) n from public.comment_reactions cr
                                where cr.comment_key = c.comment_key group by cr.emoji) x) e on true
   where c.has and c.k >= public.anon_threshold()
     and not exists (select 1 from public.comment_awards w where w.comment_key = c.comment_key)
   order by c.comment_key
  on conflict do nothing
$$;

-- 3. Obtenciones. Necesita sesión de miembro (como trophy_occ_a y _b). occ_key nunca lleva comment_key.
-- shortcut: no se mira quién reacciona (puede ser quien no fue al partido o el propio autor), por eso los mínimos
-- llevan +1; revisar si se abre la excepción.
create or replace function public.trophy_occ_rajadas(p_player uuid default null)
returns table (player_id uuid, trophy_key text, occ_key text, match_id uuid, season_id smallint, effective_on date)
language sql stable security definer set search_path = ''
set enable_nestloop = off as $$
  with mm as materialized (
    select m.id, m.played_on d, to_char(m.played_on, 'YYYY-MM') mon, w.id sid, m.voting_closes_at closes,
           coalesce(w.ends_on < current_date, false) fin, -- como en xp_expected; lo pendiente lo frena pend
           row_number() over (order by m.played_on, m.jornada nulls last, m.id) o
      from public.matches m left join public.season_windows() w on m.played_on >= w.lo and m.played_on < w.hi
     where m.published and not m.cancelled
  ), rc as materialized ( -- notas y comentarios recibidos, solo objetivos visibles
    select r.target_id pid, r.match_id mid, count(*) k, count(*) filter (where nullif(btrim(r.comment), '') is not null) c
      from public.ratings r join public.visible_match_ids() v(id) on v.id = r.match_id
     where r.kind = 'player'
     group by r.target_id, r.match_id
    having count(*) >= public.anon_threshold()
  ), rm as materialized (
    select rc.*, mm.d, mm.sid, mm.o, mm.fin, rank() over (partition by rc.mid order by rc.c desc) rk
      from rc join mm on mm.id = rc.mid
  ), ca as materialized (
    select a.target_id pid, a.match_id mid, a.comment_key ck, a.n, a.audience aud, a.backfill, rm.d, rm.sid, rm.o, rm.fin, mm.mon,
           coalesce((a.by_emoji->>'haha')::int, 0) haha, coalesce((a.by_emoji->>'fire')::int, 0) fire,
           coalesce((a.by_emoji->>'like')::int, 0) + coalesce((a.by_emoji->>'clap')::int, 0) amen,
           (select count(*) from jsonb_object_keys(a.by_emoji)) kinds
      from public.comment_awards a
      join rm on rm.mid = a.match_id and rm.pid = a.target_id
      join mm on mm.id = a.match_id
  ), pend as materialized ( -- partidos que aún pueden mover un premio de mes o temporada
    select mm.mon, mm.sid from mm where now() < mm.closes + interval '24 hours'
    union
    select mm.mon, mm.sid from rm join mm on mm.id = rm.mid
      left join (select ca.pid, ca.mid, count(*) c from ca group by ca.pid, ca.mid) f on f.pid = rm.pid and f.mid = rm.mid
     where rm.c > coalesce(f.c, 0)
  ), best as materialized (
    select ca.*, rank() over (partition by ca.mid order by ca.n desc) rk,
           rank() over (partition by ca.mon order by ca.n desc) rk_mon,
           rank() over (partition by ca.sid order by ca.n desc) rk_sid
      from ca where not ca.backfill
  ), tally as ( -- acumulados: una fila por partido
    select t.pid, v.k, v.len, v.qty, t.mid, t.sid, t.d, t.o
      from (select ca.pid, ca.mid, ca.sid, ca.d, ca.o, sum(ca.haha) haha, sum(ca.n) n from ca group by ca.pid, ca.mid, ca.sid, ca.d, ca.o) t
      cross join lateral (values ('raj_comedia', 25, t.haha), ('raj_influencer', 500, t.n)) v(k, len, qty)
    union all
    select rm.pid, 'raj_publico', 100, rm.c, rm.mid, rm.sid, rm.d, rm.o from rm
  ), own as ( -- partidos jugados y cerrados: la ausencia no está; uno sin datos o con comentario corta la racha
    select a.player_id pid, mm.id mid, mm.sid, mm.d, mm.o, coalesce(rm.k >= 5 and rm.c = 0, false) hit,
           row_number() over (partition by a.player_id order by mm.o) i
      from public.attendance a join mm on mm.id = a.match_id and now() >= mm.closes
      left join rm on rm.mid = a.match_id and rm.pid = a.player_id
     where a.role = 'played'
  ), hush as (
    select h.*, row_number() over (partition by h.pid, h.isle order by h.i) pos
      from (select own.*, own.i - row_number() over (partition by own.pid order by own.i) isle from own where own.hit) h
  ), occ as (
    -- Por comentario.
    select ca.pid, v.k, ca.mid || ':' || row_number() over (partition by ca.pid, ca.mid, v.k order by ca.ck) occ, ca.mid, ca.sid, ca.d
      from ca cross join lateral (values
        ('raj_risa', ca.haha >= 6),
        ('raj_amen', ca.amen >= 6),
        ('raj_fuego', ca.fire >= 6),
        ('raj_unanime', ca.aud >= 6 and ca.haha + ca.fire + ca.amen >= ca.aud - 1),
        ('raj_variedad', ca.kinds >= 4),
        ('raj_viral', ca.aud >= 6 and ca.n >= ceil(0.8 * (ca.aud - 1)) + 1)) v(k, ok)
     where v.ok and not ca.backfill
    union all
    -- Por partido, mes y temporada: los empates comparten y nadie suma dos veces.
    select rm.pid, v.k, rm.mid::text, rm.mid, rm.sid, rm.d
      from rm cross join lateral (values ('raj_boca', rm.c >= 8), ('raj_centro', rm.rk = 1 and rm.c >= 3)) v(k, ok) where v.ok
    union all
    select distinct b.pid, 'raj_jornada', b.mid::text, b.mid, b.sid, b.d from best b where b.rk = 1 and b.n >= 4
    union all
    select min(b.pid::text)::uuid, 'raj_doble', b.mid::text, b.mid, b.sid, b.d from best b
     where b.rk <= 2 group by b.mid, b.sid, b.d having count(*) = 2 and count(distinct b.pid) = 1 and min(b.n) >= 4
    union all
    select b.pid, 'raj_pulitzer', 'm' || b.mon, null, max(b.sid), max(b.d) from best b
     where b.rk_mon = 1 and b.n >= 6 and b.mon < to_char(current_date, 'YYYY-MM')
       and not exists (select 1 from pend where pend.mon = b.mon)
     group by b.pid, b.mon
    union all
    select b.pid, 'raj_hemeroteca', 's' || b.sid, null, b.sid, max(b.d) from best b
     where b.rk_sid = 1 and b.n >= 6 and b.fin and not exists (select 1 from pend where pend.sid = b.sid)
     group by b.pid, b.sid
    union all
    select s.pid, 'raj_estado', 's' || s.sid, null, s.sid, s.d
      from (select rm.pid, rm.sid, sum(rm.c) c, max(rm.d) d, rank() over (partition by rm.sid order by sum(rm.c) desc) rk
              from rm where rm.fin group by rm.pid, rm.sid) s
     where s.rk = 1 and s.c >= 10 and not exists (select 1 from pend where pend.sid = s.sid)
    union all
    -- Bloques completos.
    select t.pid, t.k, 'b' || g.i, t.mid, t.sid, t.d
      from (select tally.*, sum(tally.qty) over (partition by tally.pid, tally.k order by tally.o) c from tally) t
      cross join lateral generate_series(div(t.c - t.qty, t.len) + 1, div(t.c, t.len)) g(i)
    union all
    select h.pid, 'raj_silencio', 'b' || row_number() over (partition by h.pid order by h.o), h.mid, h.sid, h.d
      from hush h where h.pos % 3 = 0
  )
  select occ.pid, occ.k, occ.occ, occ.mid, occ.sid::smallint, occ.d from occ where p_player is null or occ.pid = p_player
$$;

create or replace function public.trophy_status_rajadas(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  select distinct o.trophy_key, true from public.trophy_occ_rajadas(p_player) o
$$;

-- 4. La rajada de la jornada (resumen del partido): los mismos ganadores que raj_jornada, hasta 3 empatados. null si no hay.
create function public.match_top_comment(p_match uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_agg(jsonb_build_object('target_id', t.target_id, 'name', t.display_name, 'text', t.text, 'key', t.comment_key,
                                      'reactions', t.by_emoji, 'n', t.n) order by t.comment_key)
    from (select a.target_id, p.display_name, btrim(r.comment) text, a.comment_key, a.by_emoji, a.n
            from public.comment_awards a
            join public.ratings r on r.comment_key = a.comment_key
            join public.players p on p.id = a.target_id
            join public.matches m on m.id = a.match_id and not m.cancelled
           where a.match_id = p_match and not a.backfill and a.n >= 4 and nullif(btrim(r.comment), '') is not null
             and public.results_visible(p_match) and public.comment_visible(p_match, a.target_id, 'player')
           order by rank() over (order by a.n desc), a.comment_key
           fetch first 3 rows only) t
   where t.n = (select max(x.n) from public.comment_awards x where x.match_id = p_match and not x.backfill)
$$;

revoke all on function public.rajadas_freeze(), public.trophy_occ_rajadas(uuid), public.trophy_status_rajadas(uuid),
  public.match_top_comment(uuid) from public, anon, authenticated;
grant execute on function public.match_top_comment(uuid) to authenticated;

-- 5. Backfill: lo ya pasado de 24 h se congela como histórico. Trofeos vistos (también su grado) y fechados en el
-- primer partido de la temporada, sin avisos ni noticias.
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
  perform public.rajadas_freeze();
  update public.comment_awards set backfill = true where not backfill;
  select min(m.played_on)::timestamp at time zone 'Europe/Madrid' into v_first
    from public.matches m cross join public.current_season() s
   where m.published and not m.cancelled and m.played_on >= s.lo and m.played_on < s.hi;
  insert into public.trophy_occurrences (player_id, trophy_key, occ_key, match_id, season_id, effective_on)
  select o.player_id, o.trophy_key, o.occ_key, o.match_id, o.season_id, o.effective_on
    from public.trophy_occ_rajadas() o join public.players p on p.id = o.player_id and p.active and not p.pending
  on conflict do nothing;
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at, seen_grade)
  select o.player_id, o.trophy_key, true, coalesce(v_first, now()), public.trophy_grade(count(*)::int, t.scale)
    from public.trophy_occurrences o join public.trophies t on t.key = o.trophy_key
   where t.sort between 412 and 428 and o.voided_at is null
   group by o.player_id, o.trophy_key, t.scale
  on conflict do nothing;
end $$;
