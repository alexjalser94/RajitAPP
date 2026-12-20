-- match_live_results (misma firma, permisos y estados que 0056): el nombre de cada objetivo
-- se toma de public.players (nombre actual) por target_id, no del guardado en la instantánea.
-- No cambia lo que se guarda en match_live_snapshots.
create or replace function public.match_live_results(p_match uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_s public.match_live_snapshots;
begin
  if v_me is null or not public.is_member()
     or not exists (select 1 from public.matches m where m.id = p_match and m.published) then
    return null;
  end if;
  if not exists (select 1 from public.ballots b where b.match_id = p_match and b.voter_id = v_me) then
    return jsonb_build_object('state', 'needs_vote');
  end if;
  if exists (select 1 from public.matches m where m.id = p_match and now() >= m.voting_closes_at) then
    return jsonb_build_object('state', 'final');
  end if;
  select * into v_s from public.match_live_snapshots s
   where s.match_id = p_match order by s.ballots_count desc limit 1;
  return jsonb_build_object('state', 'live', 'results', coalesce((
    select jsonb_agg(case when p.id is null then e.v
                          else e.v || jsonb_build_object('display_name', p.display_name) end order by e.i)
      from jsonb_array_elements(v_s.payload) with ordinality e(v, i)
      left join public.players p on p.id = (e.v->>'target_id')::uuid), '[]'::jsonb));
end $$;
revoke execute on function public.match_live_results(uuid) from public, anon, authenticated;
grant execute on function public.match_live_results(uuid) to authenticated;
