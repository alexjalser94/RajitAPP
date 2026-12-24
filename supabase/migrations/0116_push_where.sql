-- 0116: admin_push_control y notif_sweep (= 0113) con WHERE en sus UPDATE de push_control.
-- La API (rol authenticator) carga safeupdate y rechaza «UPDATE requires WHERE clause»; pgTAP no lo detecta.

create or replace function public.admin_push_control(p_paused boolean, p_admin_only boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  update public.push_control set paused = coalesce(p_paused, paused), admin_only = coalesce(p_admin_only, admin_only),
         updated_by = public.me(), updated_at = now()
   where id = true;
end $$;

create or replace function public.notif_sweep(p_reminders boolean default false)
returns table (derived int, sent_today int, cap int)
language plpgsql volatile security definer set search_path = '' as $$
declare
  c jsonb := public.notif_params();
  v_day date := (now() at time zone 'Europe/Madrid')::date;
  v_n int := 0;
  v_k int;
begin
  if pg_try_advisory_xact_lock(hashtext('notif_sweep'))
     and (coalesce(p_reminders, false)
          or coalesce((select pc.last_sweep_at from public.push_control pc), '-infinity') <= now() - interval '60 seconds') then
    v_n := public.notif_derive_global();

    if coalesce(p_reminders, false) then
      -- Recordatorio de asistencia: partidos en las próximas 48 h, sin inscripción ni convocatoria; máx. 2 por partido.
      insert into public.notifications (player_id, kind, match_id, ref_id)
      select p.id, 'asistencia_pendiente', m.id, md5(v_day::text)::uuid
        from public.matches m cross join public.players p
       where not m.cancelled and not m.finished
         and (m.played_on + coalesce(m.kickoff, time '00:00')) at time zone 'Europe/Madrid'
             between now() and now() + interval '48 hours'
         and p.active and p.user_id is not null and p.profile_completed
         and not exists (select 1 from public.match_signups s where s.match_id = m.id and s.player_id = p.id)
         and not exists (select 1 from public.attendance a where a.match_id = m.id and a.player_id = p.id)
         and (select count(*) from public.notifications n
               where n.player_id = p.id and n.kind = 'asistencia_pendiente' and n.match_id = m.id) < 2
      on conflict do nothing;
      get diagnostics v_k = row_count; v_n := v_n + v_k;
    end if;

    update public.push_deliveries set state = 'expired', locked_until = null, updated_at = now()
     where state = 'queued' and expires_at <= now();
    delete from public.push_deliveries
     where state in ('sent', 'failed', 'skipped', 'expired')
       and updated_at < now() - make_interval(days => (c->>'keep_days')::int);
    delete from public.push_daily where day < v_day - 7;
    update public.push_control set last_sweep_at = now() where id = true;
  end if;

  return query select v_n,
    coalesce((select d.n from public.push_daily d
               where d.day = v_day and d.player_id = '00000000-0000-0000-0000-000000000000'), 0),
    (c->>'daily_cap')::int;
end $$;

-- Permisos (como en 0113)
revoke execute on function public.admin_push_control(boolean, boolean), public.notif_sweep(boolean) from public, anon, authenticated;
grant execute on function public.admin_push_control(boolean, boolean) to authenticated;
grant execute on function public.notif_sweep(boolean) to service_role;
