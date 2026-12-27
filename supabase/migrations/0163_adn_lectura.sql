-- 0163 (v1.0.63): lectura del ADN futbolístico y sus 14 trofeos (spec 17 §9-§11). Solo lee lo publicado por 0161
-- (agregados); ningún voto, sin XP ni euros. Los trofeos salen de estados que cualquier miembro ve: no son privados.

-- 1. Catálogo de trofeos: secretos, únicos, sin XP, fuera de Cristóbal Colón.
insert into public.trophies (key, label, emoji, descripcion, sort, rarity, season, revocable, secret, negative, mode, xp_policy, colon)
select v.key, v.label, v.emoji, v.descripcion, v.sort, v.rarity, false, false, true, false, 'unique', 'CIRCULAR_ZERO', false
  from (values
    ('adn_t_cert', 'ADN certificado', '🧬', 'Consolidar tu primer ADN principal.', 398, 'common'),
    ('adn_t_mutant', 'Mutante', '🧟‍♂️', 'Cambiar 5 veces de ADN principal dentro de una temporada o varias.', 399, 'rare'),
    ('adn_t_protected', 'Especie protegida', '🐼', 'Ser el único con tu ADN principal durante 5 publicaciones seguidas.', 400, 'rare'),
    ('adn_t_clone', 'Clonación', '🐑', 'Compartir ADN principal y secundario con un compañero.', 401, 'uncommon'),
    ('adn_t_faithful', 'Fiel a sus principios', '💍', 'Mantener el mismo ADN principal toda una temporada.', 402, 'epic'),
    ('adn_t_metamorphosis', 'Metamorfosis', '🦋', 'Pasar de un ADN principal negativo a uno positivo.', 403, 'rare'),
    ('adn_t_reverse', 'Evolución inversa', '🐒', 'Pasar de un ADN principal positivo a uno negativo.', 404, 'rare'),
    ('adn_t_frankenstein', 'Doctor Frankenstein', '⚗️', 'Tener 7 ADN principales distintos.', 405, 'epic'),
    ('adn_t_double', 'Doble vida', '🎭', 'Tener principal y secundario de signo contrario.', 406, 'uncommon'),
    ('adn_t_chameleon', 'Camaleón', '🦎', 'Haber tenido ADN principal de las 5 familias.', 407, 'legendary'),
    ('adn_t_missing', 'Eslabón perdido', '🦴', 'Mantener el mismo ADN principal negativo toda una temporada.', 408, 'epic'),
    ('adn_t_dominant', 'Gen dominante', '👑', 'Mantener el mismo ADN principal durante 30 jornadas.', 409, 'legendary'),
    ('adn_t_selection', 'Selección natural', '🌿', 'Tener 3 ADN principales positivos distintos.', 410, 'rare'),
    ('adn_t_extinction', 'Especie en extinción', '🦤', 'Ser el último con un ADN que llegaron a compartir tres.', 411, 'epic')
  ) v(key, label, emoji, descripcion, sort, rarity);

-- 2. Gancho de 0154. Un hito solo premia en una publicación no silenciosa; lo reconstruido cuenta como historia.
-- «Fresca» = el principal tiene observaciones nuevas respecto al corte anterior (S17 §11.1).
-- shortcut: el 50 % de partidos de las campañas completas no descuenta los anteriores al alta.
create or replace function public.trophy_status_adn(p_player uuid) returns table (key text, ok boolean)
language sql stable security definer set search_path = '' as $$
  with mine as materialized (
    select s.publication_id pub, s.state, s.primary_id pid, p.season_id, p.seq, p.upto, p.silent, p.final, w.starts_on,
           d.polarity pol, d.family, x.polarity spol, s.secondary_id sid,
           coalesce(sc.obs > coalesce(ps.obs, 0), false) fresh
      from public.adn_states s
      join public.adn_publications p on p.id = s.publication_id
      join public.season_windows() w on w.id = p.season_id
      left join public.adn_catalog_def() d on d.id = s.primary_id
      left join public.adn_catalog_def() x on x.id = s.secondary_id
      left join public.adn_scores sc on sc.publication_id = p.id and sc.player_id = s.player_id and sc.archetype = s.primary_id
      left join public.adn_publications pp on pp.season_id = p.season_id and pp.seq = p.seq - 1
      left join public.adn_scores ps on ps.publication_id = pp.id and ps.player_id = s.player_id and ps.archetype = s.primary_id
     where s.player_id = p_player
  ), c as materialized (select * from mine where mine.state = 'consolidado' and mine.pid is not null
  ), changes as ( -- cambios dentro de la temporada: la primera asignación no cuenta
    select z.*, count(*) over (order by z.starts_on, z.seq) n
      from (select c.*, lag(c.pid) over w prev, lag(c.pol) over w prev_pol from c window w as (partition by c.season_id order by c.seq)) z
     where z.pid <> z.prev
  ), ids as ( -- primera vez de cada principal en la trayectoria
    select distinct on (c.pid) c.pid, c.pol, c.family, c.silent, c.starts_on, c.seq from c order by c.pid, c.starts_on, c.seq
  ), fam as (
    select distinct on (c.family) c.family, c.silent, c.starts_on, c.seq from c order by c.family, c.starts_on, c.seq
  ), tenure as ( -- tramos con el mismo principal; un corte desactualizado no lo rompe
    select z.state, z.silent, z.upto - min(z.upto) filter (where z.state = 'consolidado') over w days,
           count(*) filter (where z.state = 'consolidado' and z.fresh) over w fresh_n
      from (select m.*, m.seq - row_number() over (partition by m.season_id, m.pid order by m.seq) grp
              from mine m where m.pid is not null) z
    window w as (partition by z.season_id, z.pid, z.grp order by z.seq)
  ), comparable as ( -- plantilla comparable: >= 10 activos y >= 70 % con principal consolidado
    select s.publication_id pub from public.adn_states s
     where s.publication_id in (select c.pub from c)
     group by s.publication_id
    having count(*) >= 10 and count(*) filter (where s.state = 'consolidado') >= 0.7 * count(*)
  ), sole as materialized (
    select c.* from c join comparable k on k.pub = c.pub
     where not exists (select 1 from public.adn_states o where o.publication_id = c.pub and o.player_id <> p_player
                          and o.state = 'consolidado' and o.primary_id = c.pid)
  ), protected as (
    select z.silent, count(*) filter (where z.fresh) over (partition by z.season_id, z.pid, z.grp order by z.seq) n
      from (select s.*, s.seq - row_number() over (partition by s.season_id, s.pid order by s.seq) grp from sole s) z
  ), campaign as ( -- temporada cerrada entera con un solo principal (desde J6, primer corte posible)
    select min(c.pol) pol
      from mine f
      join public.adn_publications p on p.season_id = f.season_id and p.upto >= 6 and p.upto <= f.upto
      left join c on c.pub = p.id
     where f.final and not f.silent
     group by f.season_id, f.upto
    having count(c.pub) = count(*) and count(distinct c.pid) = 1 and count(*) filter (where c.fresh) >= 4
       and (select count(*) >= 5 and 2 * count(*) >= f.upto
              from public.adn_matches(f.season_id) m join public.attendance a on a.match_id = m.match_id
             where m.ord <= f.upto and a.player_id = p_player and a.role = 'played')
  )
  select v.key, v.ok from (values
    ('adn_t_cert', exists (select 1 from c where not c.silent)),
    ('adn_t_mutant', exists (select 1 from changes h where not h.silent and h.n >= 5)),
    ('adn_t_protected', exists (select 1 from protected r where not r.silent and r.n >= 5)),
    ('adn_t_clone', exists (select 1 from c join public.adn_states o on o.publication_id = c.pub and o.player_id <> p_player
                             where not c.silent and o.state = 'consolidado' and o.primary_id = c.pid and o.secondary_id = c.sid)),
    ('adn_t_faithful', exists (select 1 from campaign)),
    ('adn_t_metamorphosis', exists (select 1 from changes h where not h.silent and h.prev_pol = -1 and h.pol = 1)),
    ('adn_t_reverse', exists (select 1 from changes h where not h.silent and h.prev_pol = 1 and h.pol = -1)),
    ('adn_t_frankenstein', exists (select 1 from (select i.silent, count(*) over (order by i.starts_on, i.seq) n from ids i) z
                                    where not z.silent and z.n >= 7)),
    ('adn_t_double', exists (select 1 from c where not c.silent and c.pol * c.spol = -1)),
    ('adn_t_chameleon', exists (select 1 from (select f.silent, count(*) over (order by f.starts_on, f.seq) n from fam f) z
                                 where not z.silent and z.n >= 5)),
    ('adn_t_missing', exists (select 1 from campaign g where g.pol = -1)),
    ('adn_t_dominant', exists (select 1 from tenure t where not t.silent and t.state = 'consolidado' and t.days >= 30 and t.fresh_n >= 10)),
    ('adn_t_selection', exists (select 1 from (select i.silent, count(*) over (order by i.starts_on, i.seq) n from ids i where i.pol = 1) z
                                 where not z.silent and z.n >= 3)),
    -- último con un ADN que tuvieron 3 a la vez, en dos cortes seguidos; los otros cambiaron, no se fueron
    ('adn_t_extinction', exists (
       select 1 from sole b
         join sole a on a.season_id = b.season_id and a.seq = b.seq - 1 and a.pid = b.pid
        where not b.silent and exists (
          select 1 from public.adn_publications q
            join public.adn_states h on h.publication_id = q.id and h.state = 'consolidado' and h.primary_id = b.pid
           where q.season_id = b.season_id and q.seq < a.seq
           group by q.id
          having count(*) >= 3 and count(*) filter (where h.player_id <> p_player and exists (
                   select 1 from public.adn_states n where n.publication_id = b.pub and n.player_id = h.player_id
                      and n.state = 'consolidado' and n.primary_id <> b.pid)) >= 2)))
  ) v(key, ok)
$$;

-- 3. Lectura (miembros). Compatibilidad en enteros: no es una nota ni debe dejar despejar nada.
create function public.adn_catalog()
returns table (id text, ord int, name text, emoji text, family text, phrase text)
language sql stable security definer set search_path = '' as $$
  select c.id, c.ord, c.name, c.emoji, c.family, c.phrase from public.adn_catalog_def() c
   where c.enabled and public.is_member() order by c.ord
$$;

-- current = último corte con el jugador (archived si es de otra temporada); reference = último consolidado anterior
-- mientras la temporada en curso sigue en evaluación; history = todos los cortes, en orden (historial y evolución).
create function public.player_adn(p_player uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  with h as (
    select w.starts_on, p.seq, s.state, s.primary_id, p.season_id,
           jsonb_build_object('season_id', p.season_id, 'upto', p.upto, 'published_at', p.published_at, 'state', s.state,
             'primary_id', s.primary_id, 'primary_score', round(s.primary_score),
             'secondary_id', s.secondary_id, 'secondary_score', round(s.secondary_score), 'evidence', s.evidence) j
      from public.adn_states s
      join public.adn_publications p on p.id = s.publication_id
      join public.season_windows() w on w.id = p.season_id
     where s.player_id = p_player
  ), last as (select * from h order by h.starts_on desc, h.seq desc limit 1)
  select jsonb_build_object(
      'current', (select l.j || jsonb_build_object('archived', l.season_id <> (select c.id from public.current_season() c)) from last l),
      'reference', (select h.j from h, last l where l.state = 'evaluacion' and h.season_id <> l.season_id and h.primary_id is not null
                     order by h.starts_on desc, h.seq desc limit 1),
      'history', coalesce((select jsonb_agg(h.j - 'evidence' order by h.starts_on, h.seq) from h), '[]'))
   where public.is_member()
$$;

-- Plantilla en activo en el último corte de la temporada. Solo cuenta el principal consolidado.
create function public.team_adn(p_season smallint default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  with pub as (
    select p.* from public.adn_publications p
     where p.season_id = coalesce(p_season, (select c.id from public.current_season() c))
     order by p.seq desc limit 1
  ), s as (
    select st.state, st.primary_id, d.family
      from pub join public.adn_states st on st.publication_id = pub.id
      join public.players pl on pl.id = st.player_id and pl.active and not pl.pending
      left join public.adn_catalog_def() d on d.id = st.primary_id
  )
  select jsonb_build_object('season_id', pub.season_id, 'upto', pub.upto, 'published_at', pub.published_at,
      'classified', (select count(*) from s where s.state = 'consolidado'),
      'evaluating', (select count(*) from s where s.state = 'evaluacion'),
      'no_dominant', (select count(*) from s where s.state = 'sin_dominante'),
      'stale', (select count(*) from s where s.state = 'desactualizado'),
      'archetypes', coalesce((select jsonb_object_agg(a.primary_id, a.n) from
         (select s.primary_id, count(*) n from s where s.state = 'consolidado' group by s.primary_id) a), '{}'),
      'families', coalesce((select jsonb_object_agg(f.family, f.n) from
         (select s.family, count(*) n from s where s.state = 'consolidado' group by s.family) f), '{}'))
    from pub where public.is_member()
$$;

revoke all on function public.trophy_status_adn(uuid), public.adn_catalog(), public.player_adn(uuid), public.team_adn(smallint)
  from public, anon, authenticated;
grant execute on function public.adn_catalog(), public.player_adn(uuid), public.team_adn(smallint) to authenticated;

-- 4. Backfill (como 0160): solo añade, ya visto y fechado en el primer partido de la temporada. Lo reconstruido por
-- 0161 es silencioso, así que solo concede lo que venga de cortes publicados después.
set local statement_timeout = 0;
with first as (
  select min(m.played_on)::timestamp at time zone 'Europe/Madrid' at
    from public.matches m cross join public.current_season() s
   where m.published and not m.cancelled and m.played_on >= s.lo and m.played_on < s.hi
), won as (
  insert into public.player_trophies (player_id, trophy_key, seen, unlocked_at)
  select p.id, v.key, true, coalesce(first.at, now())
    from public.players p cross join first cross join lateral public.trophy_status_adn(p.id) v
   where p.active and not p.pending and v.ok
  on conflict do nothing
  returning player_id, trophy_key
)
insert into public.trophy_occurrences (player_id, trophy_key, occ_key)
select won.player_id, won.trophy_key, 'u' from won
on conflict do nothing;
