-- 0083: reacciones con emoji a los comentarios anónimos (match_comments / player_feedback).
-- * ratings.comment_key: clave opaca y aleatoria de cada valoración para poder reaccionar sin exponer ratings.id.
--   NUNCA cambiar el default a uuidv7, secuencia ni nada derivado de la fecha: revelaría el orden de voto.
-- * comment_reactions guarda quién REACCIONA (no quién comentó). Sin fecha. Una reacción por persona y comentario.
-- * Recuentos solo con la votación cerrada y resultados visibles; en vivo solo se ve la reacción propia.
-- * Comentarios de equipo (team_ratings) fuera de alcance.

alter table public.ratings add column comment_key uuid not null default gen_random_uuid();
alter table public.ratings add constraint ratings_comment_key_key unique (comment_key);

create table public.comment_reactions (
  comment_key uuid not null references public.ratings(comment_key) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  emoji text not null check (emoji in ('like', 'haha', 'fire', 'wow', 'clap', 'skull')),
  primary key (comment_key, player_id)
);
alter table public.comment_reactions enable row level security;
revoke all on public.comment_reactions from public, anon, authenticated;

-- Interna (sin grant): regla única de visibilidad de los comentarios de un objetivo en un partido.
create function public.comment_visible(p_match uuid, p_target uuid, p_kind public.rating_kind) returns boolean
language sql stable security definer set search_path = '' as $$
  select (public.results_visible(p_match)
          and (select count(*) from public.ratings r
                where r.match_id = p_match and r.target_id = p_target and r.kind = p_kind)
              >= public.anon_threshold())
      or public.live_comments_visible(p_match, p_target, p_kind)
$$;
revoke execute on function public.comment_visible(uuid, uuid, public.rating_kind) from public, anon, authenticated;

-- Interna (sin grant): {"counts": {emoji: n} | null (en vivo), "mine": emoji | null}.
create function public.comment_reaction_json(p_key uuid, p_match uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'counts', case when public.results_visible(p_match) then
                (select coalesce(jsonb_object_agg(x.emoji, x.n), '{}'::jsonb)
                   from (select cr.emoji, count(*) n from public.comment_reactions cr
                          where cr.comment_key = p_key group by cr.emoji) x)
              end,
    'mine', (select cr.emoji from public.comment_reactions cr
              where cr.comment_key = p_key and cr.player_id = public.me()))
$$;
revoke execute on function public.comment_reaction_json(uuid, uuid) from public, anon, authenticated;

create function public.set_comment_reaction(p_key uuid, p_emoji text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_ok boolean;
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  if p_emoji is not null and p_emoji not in ('like', 'haha', 'fire', 'wow', 'clap', 'skull') then
    raise exception 'Reacción no válida.';
  end if;
  select public.comment_visible(r.match_id, r.target_id, r.kind) into v_ok
    from public.ratings r
   where r.comment_key = p_key and nullif(btrim(r.comment), '') is not null;
  if not coalesce(v_ok, false) then
    raise exception 'Comentario no disponible.';
  end if;
  if p_emoji is null then
    delete from public.comment_reactions where comment_key = p_key and player_id = v_me;
  else
    insert into public.comment_reactions (comment_key, player_id, emoji) values (p_key, v_me, p_emoji)
    on conflict (comment_key, player_id) do update set emoji = excluded.emoji;
  end if;
exception when foreign_key_violation then
  raise exception 'Comentario no disponible.';
end $$;
revoke all on function public.set_comment_reaction(uuid, text) from public, anon, authenticated;
grant execute on function public.set_comment_reaction(uuid, text) to authenticated;

-- match_comments: cambia el tipo de retorno (key + reactions). Orden estable por clave aleatoria.
drop function public.match_comments(uuid);
create function public.match_comments(p_match uuid)
returns table (target text, comment text, key uuid, reactions jsonb)
language sql stable security definer set search_path = '' as $$
  select p.display_name, r.comment, r.comment_key, public.comment_reaction_json(r.comment_key, p_match)
    from public.ratings r join public.players p on p.id = r.target_id
   where r.match_id = p_match and r.comment is not null
     and public.comment_visible(p_match, r.target_id, r.kind)
   order by p.display_name, r.comment_key
$$;
revoke execute on function public.match_comments(uuid) from public, anon, authenticated;
grant execute on function public.match_comments(uuid) to authenticated;

-- player_feedback (misma firma, = 0069) + comment_items [{key, text, reactions}]; 'comments' se conserva.
create or replace function public.player_feedback(p_player uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  return (
    with vis as (
      select m.id as match_id from public.matches m
       where public.comment_visible(m.id, p_player, 'player')
    ), rr as (
      select r.score, r.comment, r.badges, r.comment_key, r.match_id
        from public.ratings r join vis on vis.match_id = r.match_id
       where r.target_id = p_player and r.kind = 'player'
    ), bd as (
      select b.key, b.label, b.emoji, b.kind, count(*) n
        from rr cross join lateral unnest(rr.badges) bk
        join public.badges b on b.key = bk
       group by b.key, b.label, b.emoji, b.kind
    )
    select jsonb_build_object(
      'n_matches', (select count(*) from vis),
      'n_ratings', (select count(*) from rr),
      'avg_score', (select round(avg(score), 2) from rr),
      'n_comments', (select count(*) from rr where nullif(btrim(comment), '') is not null),
      'top_positive', (select coalesce(jsonb_agg(jsonb_build_object('label', x.label, 'emoji', x.emoji, 'n', x.n)
                                       order by x.n desc, x.label), '[]')
                         from (select * from bd where kind = 'positive' order by n desc, label limit 3) x),
      'top_negative', (select coalesce(jsonb_agg(jsonb_build_object('label', x.label, 'emoji', x.emoji, 'n', x.n)
                                       order by x.n desc, x.label), '[]')
                         from (select * from bd where kind = 'negative' order by n desc, label limit 3) x),
      'badges', (select coalesce(jsonb_agg(jsonb_build_object('key', x.key, 'label', x.label, 'emoji', x.emoji,
                                                              'kind', x.kind, 'n', x.n)
                                           order by x.n desc, x.label), '[]') from bd x),
      'comments', (select coalesce(jsonb_agg(c.t order by random()), '[]')
                     from (select btrim(comment) t from rr where nullif(btrim(comment), '') is not null) c),
      'comment_items', (select coalesce(jsonb_agg(jsonb_build_object('key', c.comment_key, 'text', btrim(c.comment),
                                          'reactions', public.comment_reaction_json(c.comment_key, c.match_id))
                                        order by c.comment_key), '[]')
                          from rr c where nullif(btrim(c.comment), '') is not null))
  );
end $$;
