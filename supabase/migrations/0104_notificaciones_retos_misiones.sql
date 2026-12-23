-- RajitAPP 0104: notificaciones de retos y misiones.
-- * notifications gana ref_id (challenges.id en los retos; null en rajada/misiones). La unicidad pasa a
--   (player_id, kind, match_id, ref_id) para permitir varios retos por partido; la rajada sigue siendo una por partido.
-- * my_notifications() (rajada, la llama my_trophies) NO cambia. Nueva my_notifications_v2() con los kinds nuevos,
--   derivados al leer (insert-on-read idempotente como 0010) y revalidados al devolver (reto retirado => oculto).
-- * Solo lee challenges/challenge_results/mission_assignments/mission_results del propio jugador (me()). Nunca
--   ratings/ballots/award_votes ni la misión (clave/params) antes de desclasificar: 'mision_asignada' solo dice que hay una.

alter table public.notifications add column ref_id uuid;
alter table public.notifications drop constraint notifications_player_id_kind_match_id_key;
create unique index notifications_unique
  on public.notifications (player_id, kind, match_id, coalesce(ref_id, '00000000-0000-0000-0000-000000000000'::uuid));

create function public.my_notifications_v2()
returns table (id uuid, kind text, match_id uuid, ref_id uuid, opponent text, played_on date, info jsonb)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;

  insert into public.notifications (player_id, kind, match_id, ref_id)
  select v_me, 'reto_recibido', c.match_id, c.id from public.challenges c
   where c.receiver_id = v_me and c.status = 'pending'
  union all
  select v_me, 'reto_respondido', c.match_id, c.id from public.challenges c
   where c.sender_id = v_me and c.status in ('accepted', 'rejected')
  union all
  select v_me, 'mision_asignada', ma.match_id, null from public.mission_assignments ma
    join public.matches m on m.id = ma.match_id
   where ma.player_id = v_me and not m.finished and not m.cancelled
  on conflict do nothing;

  -- Resultados: solo partidos con algún reto/misión propia aún sin notificar (challenge_results/mission_results son caros).
  insert into public.notifications (player_id, kind, match_id, ref_id)
  select v_me, 'reto_resultado', r.match_id, r.challenge_id
    from (select distinct c.match_id from public.challenges c
           where c.status = 'accepted' and v_me in (c.sender_id, c.receiver_id)
             and not exists (select 1 from public.notifications n
                              where n.player_id = v_me and n.kind = 'reto_resultado' and n.ref_id = c.id)) cm
    cross join lateral public.challenge_results(cm.match_id) r
   where v_me in (r.sender_id, r.receiver_id) and r.state <> 'pending_result'
  on conflict do nothing;

  insert into public.notifications (player_id, kind, match_id)
  select v_me, 'mision_resultado', r.match_id
    from (select ma.match_id from public.mission_assignments ma join public.matches m on m.id = ma.match_id
           where ma.player_id = v_me and m.finished and not m.cancelled
             and not exists (select 1 from public.notifications n
                              where n.player_id = v_me and n.kind = 'mision_resultado' and n.match_id = ma.match_id)) mm
    cross join lateral public.mission_results(mm.match_id) r
   where r.player_id = v_me and r.revealed and r.state in ('completed', 'failed', 'void')
  on conflict do nothing;

  -- ponytail: challenge_results/mission_results se recalculan al devolver las no leídas (una vez por fila);
  -- con pocas no leídas a la vez es barato. Si crece, materializar el estado en la fila.
  return query
  select x.id, x.kind, x.match_id, x.ref_id, x.opponent, x.played_on, x.info from (
    select n.id, n.kind, n.match_id, n.ref_id, m.opponent, m.played_on, n.created_at,
           case
             when n.kind in ('reto_recibido', 'reto_respondido') then
               (select jsonb_build_object('rival', p.display_name, 'modality', c.modality, 'stake', c.stake, 'status', c.status)
                  from public.challenges c join public.players p
                    on p.id = case when c.sender_id = v_me then c.receiver_id else c.sender_id end
                 where c.id = n.ref_id and v_me in (c.sender_id, c.receiver_id)
                   and c.status = case when n.kind = 'reto_recibido' then 'pending' else c.status end
                   and (n.kind = 'reto_recibido' or c.status in ('accepted', 'rejected')))
             when n.kind = 'reto_resultado' then
               (select jsonb_build_object('rival', p.display_name, 'modality', r.modality, 'stake', r.stake,
                         'status', case when r.state = 'win' then case when r.winner_id = v_me then 'won' else 'lost' end
                                        else r.state end)
                  from public.challenge_results(n.match_id) r join public.players p
                    on p.id = case when r.sender_id = v_me then r.receiver_id else r.sender_id end
                 where r.challenge_id = n.ref_id and r.state <> 'pending_result')
             when n.kind = 'mision_asignada' then
               (select '{}'::jsonb from public.mission_assignments ma
                 where ma.match_id = n.match_id and ma.player_id = v_me and not m.cancelled)
             when n.kind = 'mision_resultado' then
               (select jsonb_build_object('status', r.state) from public.mission_results(n.match_id) r
                 where r.player_id = v_me and r.revealed and r.state in ('completed', 'failed', 'void'))
           end info
      from public.notifications n join public.matches m on m.id = n.match_id
     where n.player_id = v_me and n.read_at is null and n.kind <> 'rajada') x
   where x.info is not null
   order by x.created_at;
end $$;

-- Sin avalancha al desplegar: lo que ya era cierto antes de 0104 queda como leído.
insert into public.notifications (player_id, kind, match_id, ref_id, read_at)
select c.receiver_id, 'reto_recibido', c.match_id, c.id, now() from public.challenges c where c.status = 'pending'
union all
select c.sender_id, 'reto_respondido', c.match_id, c.id, now() from public.challenges c where c.status in ('accepted', 'rejected')
union all
select ma.player_id, 'mision_asignada', ma.match_id, null, now() from public.mission_assignments ma
union all
select p.pid, 'reto_resultado', r.match_id, r.challenge_id, now()
  from public.challenge_results(null) r cross join lateral (values (r.sender_id), (r.receiver_id)) p(pid)
 where r.state <> 'pending_result'
union all
select r.player_id, 'mision_resultado', r.match_id, null, now()
  from public.mission_results(null) r where r.revealed and r.state in ('completed', 'failed', 'void')
on conflict do nothing;

revoke execute on function public.my_notifications_v2() from public, anon, authenticated;
grant execute on function public.my_notifications_v2() to authenticated;
