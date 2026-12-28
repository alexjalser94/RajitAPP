-- 0175 (v1.1.9): navegar ya no calcula trofeos ni récords. Las pantallas leen lo guardado y el cálculo queda en
-- progress_cron, que ahora se repite en cuanto cambian los datos y no solo una vez al día.

-- Huella de los datos que dan trofeos y momento en que cambió por última vez.
alter table public.press_state
  add column trophies_sig text not null default '',
  add column trophies_changed_at timestamptz not null default '-infinity';

-- Lectura de la vitrina propia (el select que tenía my_trophies). Mismo enmascarado de secretos.
create function public.my_trophies_saved()
returns table(key text, label text, emoji text, descripcion text, unlocked_at timestamptz, rarity text, mode text, grade int, n int, next_at int)
language sql stable security definer set search_path = ''
as $$
  -- Secreto no conseguido: sin key real, nombre, emoji, regla ni modo. Bloqueado: grado y n 0, sin próximo umbral.
  select case when x.hidden then 'secreto_' || x.sort else x.key end,
         case when x.hidden then 'Trofeo secreto' else x.label end,
         case when x.hidden then '❓' else x.emoji end,
         case when x.hidden then '' else x.descripcion end,
         x.at, x.rarity, case when x.hidden then null else x.mode end,
         g.grade, x.got,
         case when x.at is not null then (public.trophy_thresholds(x.scale))[g.grade + 1] end
    from (
      select t.key, t.label, t.emoji, t.descripcion, t.sort, t.rarity, t.mode, t.scale, u.at,
             t.secret and pt.unlocked_at is null hidden,
             -- Sin obtenciones sincronizadas todavía cuenta la del propio desbloqueo.
             case when u.at is null then 0 else greatest(1, coalesce(o.c, 0)) end got
        from public.trophies t
        left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = public.me()
        left join (select y.trophy_key, count(*)::int c from public.trophy_occurrences y
                    where y.player_id = public.me() and y.voided_at is null group by y.trophy_key) o on o.trophy_key = t.key
        -- 'rajado' solo se muestra mientras algun partido con resultados visibles siga con media negativa.
        cross join lateral (select case when t.key = 'rajado' and not exists (select 1 from public.stat_rows() r
                                                                               where r.target_id = public.me() and r.avg_score < 0)
                                        then null else pt.unlocked_at end at) u
       where public.me() is not null and public.is_member()) x
    cross join lateral (select public.trophy_grade(x.got, x.scale) grade) g
   order by x.sort
$$;
revoke all on function public.my_trophies_saved() from public, anon, authenticated;
grant execute on function public.my_trophies_saved() to authenticated;

-- Igual que 0154 (recalcula y devuelve); la app ya no la llama. Se conserva para las pestañas con la versión anterior.
create or replace function public.my_trophies(p_year int)
returns table(key text, label text, emoji text, descripcion text, unlocked_at timestamptz, rarity text, mode text, grade int, n int, next_at int)
language plpgsql security definer set search_path = '' set statement_timeout = '30s'
as $$
declare
  v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  -- 0107: caché de records_book (trofeos de récords). Un fallo no tumba el resto de trofeos.
  begin
    perform public.records_cache_refresh();
  exception when others or query_canceled then
    raise warning 'my_trophies records_cache_refresh: % %', sqlstate, sqlerrm;
  end;
  perform public.trophy_grant(v_me);
  return query select s.* from public.my_trophies_saved() s;
end $$;

-- Libro, ficha de jugador, detalle y «en peligro» leen la copia; solo se calcula aquí si aún no existe ninguna.
create or replace function public.records_book_cached()
returns jsonb
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  begin
    -- Si otro ya la está haciendo se sirve lo que haya sin esperar.
    perform 1 from public.records_cache c where c.id = 1 and c.at = '-infinity' for update skip locked;
    if found then perform public.records_cache_refresh(); end if;
  exception when others or query_canceled then
    raise warning 'records_book_cached: % %', sqlstate, sqlerrm;
  end;
  return (select c.j from public.records_cache c where c.id = 1);
end $$;

-- 30 s: el refresco de récords no cabe en los 8 s de la API, y las visitas ya no lo hacen.
create or replace function public.progress_cron(p_step text)
returns boolean
language plpgsql security definer set search_path = '' set statement_timeout = '30s'
as $$
declare
  v_admin uuid;
  v_p uuid;
  v_done timestamptz;
  v_grant timestamptz;
  v_sig text;
  v_since timestamptz; -- lo calculado antes de este momento está caducado
begin
  if p_step is null or p_step not in ('trofeos', 'rajadas', 'adn', 'xp') then
    raise exception 'paso desconocido' using errcode = '22023';
  end if;
  -- Como press_cron: sesión de un admin activo SOLO en esta transacción.
  select p.user_id into v_admin from public.players p
   where p.active and p.is_admin and p.profile_completed and p.user_id is not null order by p.created_at limit 1;
  if v_admin is null then return false; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('progress_cron', 0)) then return false; end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_admin::text, true);

  if p_step = 'xp' then perform public.xp_sync(); return false; end if;
  if p_step = 'adn' then perform public.adn_sync(); return false; end if;
  if p_step = 'rajadas' then perform public.rajadas_freeze(); return false; end if;

  -- Partidos terminados (y si su votación ya cerró), alineaciones, informes, asistencias, honoríficos, rajadas congeladas
  -- y premios revelados. Sin votos ni recibos: solo cuentan al cerrar la votación.
  -- shortcut: retos, prensa y mercado sin partido nuevo esperan a la pasada diaria; añadirlos aquí si urge.
  select md5(concat_ws('|',
           (select string_agg(m::text || (m.voting_closes_at <= now()), ',' order by m.id) from public.matches m where m.finished),
           (select string_agg(a::text, ',' order by a.match_id, a.player_id)
              from public.attendance a join public.matches m on m.id = a.match_id where m.finished),
           (select string_agg(r::text, ',' order by r.match_id, r.player_id) from public.match_reports r),
           (select string_agg(s::text, ',' order by s.match_id, s.assister_id, s.scorer_id) from public.match_assists s),
           (select string_agg(h.player_id || h.trophy_key, ',' order by h.player_id, h.trophy_key, h.season) from public.honorary_trophies h),
           (select count(*) from public.comment_awards),
           (select count(*) from public.season_award_results r where r.revealed_at is not null))) into v_sig;
  update public.press_state set trophies_sig = v_sig, trophies_changed_at = now() where id and trophies_sig <> v_sig;
  if found then return true; end if; -- suelta ya la fila: el refresco de abajo puede durar segundos
  select greatest(date_trunc('day', now()), s.trophies_changed_at) into v_since from public.press_state s where s.id;

  select p.id, g.trophies_at, g.grant_at into v_p, v_done, v_grant
    from public.players p left join public.player_progress g on g.player_id = p.id
   where p.active and not p.pending and (g.trophies_at is null or g.trophies_at < v_since)
   order by g.trophies_at nulls first, p.id limit 1;
  if v_p is null then return false; end if;

  -- Los trofeos de récords leen la caché: se rehace antes que ellos.
  if exists (select 1 from public.records_cache c where c.id = 1 and c.at < v_since) then
    begin
      update public.records_cache set at = '-infinity' where id = 1; -- salta el TTL, como phase_c_freeze
      perform public.records_cache_refresh();
      return true;
    exception when others or query_canceled then
      raise warning 'progress_cron records_cache_refresh: % %', sqlstate, sqlerrm;
    end;
  end if;

  begin
    -- Una concesión anterior al cambio no vale: se repite antes de reconciliar.
    if v_grant is null or v_grant <= coalesce(v_done, '-infinity') or v_grant < v_since then
      perform public.trophy_grant(v_p);
      insert into public.player_progress (player_id, grant_at) values (v_p, clock_timestamp())
      on conflict (player_id) do update set grant_at = excluded.grant_at;
      return true;
    end if;
    perform public.trophies_reconcile(v_p);
  exception when others or query_canceled then
    raise warning 'progress_cron trofeos %: % %', v_p, sqlstate, sqlerrm;
  end;
  insert into public.player_progress (player_id, trophies_at) values (v_p, clock_timestamp())
  on conflict (player_id) do update set trophies_at = excluded.trophies_at;
  return exists (select 1 from public.players p left join public.player_progress g on g.player_id = p.id
                  where p.active and not p.pending and (g.trophies_at is null or g.trophies_at < v_since));
end $$;
