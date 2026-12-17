-- RajitAPP 0016: "Lo que dicen de ti" (perfil de cualquier jugador, visible para todo el equipo).
-- Anonimato (mismo criterio que match_comments/stat_rows): solo partidos con results_visible() y en los
-- que el jugador tiene >= anon_threshold() ratings de tipo player. Sin ids, fechas ni partido de cada
-- comentario; comentarios en orden aleatorio. Nada lee ratings desde el cliente.
create function public.player_feedback(p_player uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  return (
    with vis as (
      select r.match_id from public.ratings r
       where r.target_id = p_player and r.kind = 'player' and public.results_visible(r.match_id)
       group by r.match_id
      having count(*) >= public.anon_threshold()
    ), rr as (
      select r.score, r.comment, r.pos_badge, r.neg_badge
        from public.ratings r join vis on vis.match_id = r.match_id
       where r.target_id = p_player and r.kind = 'player'
    ), bd as (
      select b.label, b.emoji, b.kind, count(*) n
        from rr cross join lateral unnest(array[rr.pos_badge, rr.neg_badge]) bk
        join public.badges b on b.key = bk
       group by b.label, b.emoji, b.kind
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
      'comments', (select coalesce(jsonb_agg(c.t order by random()), '[]')
                     from (select btrim(comment) t from rr where nullif(btrim(comment), '') is not null) c))
  );
end $$;

revoke execute on function public.player_feedback(uuid) from public, anon, authenticated;
grant execute on function public.player_feedback(uuid) to authenticated;
