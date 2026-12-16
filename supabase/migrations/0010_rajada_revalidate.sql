-- RajitAPP 0010: la rajada se revalida en cada llamada (partido reabierto/despublicado => oculta).
-- Todo sale de stat_rows() (results_visible + umbral k); nada lee ratings/award_votes/month_votes.

create or replace function public.my_notifications()
returns table (id uuid, kind text, match_id uuid, opponent text, played_on date)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;
  insert into public.notifications (player_id, kind, match_id)
  select v_me, 'rajada', s.match_id
    from public.stat_rows() s
   where s.target_id = v_me and s.avg_score < 0
     and (select count(*) from public.ballots b where b.match_id = s.match_id) >=
         (select count(*) from public.attendance a join public.players p on p.id = a.player_id
           where a.match_id = s.match_id and p.active and p.profile_completed)
  on conflict do nothing;
  return query
  select n.id, n.kind, n.match_id, m.opponent, m.played_on
    from public.notifications n join public.matches m on m.id = n.match_id
   where n.player_id = v_me and n.read_at is null
     and exists (select 1 from public.stat_rows() s
                  where s.match_id = n.match_id and s.target_id = v_me and s.avg_score < 0)
   order by n.created_at;
end $$;

create or replace function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  insert into public.player_trophies (player_id, trophy_key)
  with s as (
    select * from public.stat_rows()
     where target_id = v_me and extract(year from played_on) = p_year
  ), streak as (
    select min(avg_score) over (order by played_on, match_id rows between 2 preceding and current row) mn,
           count(*) over (order by played_on, match_id rows between 2 preceding and current row) c
      from s
  ), st as (
    select (select count(*) from s) rated,
           (select count(*) from public.attendance a join public.matches m on m.id = a.match_id
             where a.player_id = v_me and a.role = 'played' and m.published
               and extract(year from m.played_on) = p_year) played,
           (select avg(avg_score) from s) avg,
           (select count(*) from s where mvp) mvps,
           (select count(*) from s where vaya_dia) vds,
           exists (select 1 from streak where c = 3 and mn >= 7) racha,
           exists (select 1 from public.stat_rows() r where r.target_id = v_me and r.avg_score < 0) rajado
  )
  select v_me, t.k from st, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado)
  ) t(k, ok) where t.ok
  on conflict do nothing;
  return query
  -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
  select t.key, t.label, t.emoji, t.descripcion,
         case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                    where r.target_id = v_me and r.avg_score < 0)
              then null else pt.unlocked_at end
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;

revoke execute on function public.my_notifications(), public.my_trophies(int) from public, anon, authenticated;
grant execute on function public.my_notifications(), public.my_trophies(int) to authenticated;
