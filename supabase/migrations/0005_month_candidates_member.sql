-- RajitAPP 0005: month_candidates solo para miembros (como el resto de stats).
-- submit_month_vote la llama internamente: sigue valido porque auth.uid() se conserva en security definer.
-- create or replace conserva los grants de 0004.
create or replace function public.month_candidates(p_month date)
returns table (player_id uuid, display_name text, avatar_path text, avg_top3 numeric, n_matches bigint)
language sql stable security definer set search_path = '' as $$
  with s as (
    select target_id, avg_score,
           row_number() over (partition by target_id order by avg_score desc) rn,
           count(*) over (partition by target_id) n
      from public.stat_rows()
     where played_on >= date_trunc('month', p_month)::date
       and played_on < (date_trunc('month', p_month) + interval '1 month')::date
  )
  select p.id, p.display_name, p.avatar_path, round(avg(s.avg_score), 2), max(s.n)
    from s join public.players p on p.id = s.target_id
   where s.rn <= 3 and s.n >= 2 and public.is_member()
   group by p.id, p.display_name, p.avatar_path
   order by 4 desc, 2, 1
   limit 3
$$;
