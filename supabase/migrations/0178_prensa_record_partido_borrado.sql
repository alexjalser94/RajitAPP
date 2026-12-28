-- 0178 (v1.1.14): = 0143 salvo una condición. Desde 0175 records_cache solo la rehace progress_cron: tras borrar un
-- partido queda citándolo, la noticia del récord viola news_match_id_fkey, press_generate_full no se completa y
-- press_weekly no publica el ejemplar.

create or replace function public.press_records_forma() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_base jsonb;
  v_new jsonb;
  r record;
begin
  select ps.record_base into v_base from public.press_state ps;
  v_new := v_base;
  for r in
    select e->>'key' k, (e->>'value')::numeric v, e->>'dir' d, e->'holders' h
      from public.records_cache c cross join jsonb_array_elements(c.j) e
     where c.id = 1 and e->>'times_broken' is not null and e->>'minor' is null
       -- 0178: la copia puede citar un partido ya borrado. Se salta la marca entera (la base no sube) hasta que se rehaga.
       and (e->'holders'->0->>'match_id' is null
            or exists (select 1 from public.matches m where m.id = (e->'holders'->0->>'match_id')::uuid))
  loop
    if v_base->r.k is null then
      v_new := v_new || jsonb_build_object(r.k, r.v);  -- clave nueva: línea base sin noticia
    elsif (case when r.d = 'min' then r.v < (v_base->>r.k)::numeric else r.v > (v_base->>r.k)::numeric end) then
      -- Mejorar la marca propia no es noticia (spec §13.4): la base sube en silencio. Si por el camino hubo
      -- además un relevo (BROKEN/RECAPTURED) desde la última pasada, sí se publica.
      insert into public.news (event_key, kind, match_id, player_ids, params)
      select q.*
        from (values ('record:' || r.k || ':' || r.v, 'record', (r.h->0->>'match_id')::uuid,
              coalesce((select array_agg(distinct (x->>'player_id')::uuid) from jsonb_array_elements(r.h) x
                         where x->>'player_id' is not null), '{}'),
              jsonb_build_object('key', r.k, 'value', r.v, 'prev', (v_base->>r.k)::numeric, 'dir', r.d))
      ) q
       where not exists (select 1 from public.record_events s where s.key = r.k and s.type = 'SELF_IMPROVED'
                            and (case when r.d = 'min' then s.value < (v_base->>r.k)::numeric
                                      else s.value > (v_base->>r.k)::numeric end))
          or exists (select 1 from public.record_events s where s.key = r.k and s.type in ('BROKEN', 'RECAPTURED')
                        and (case when r.d = 'min' then s.value < (v_base->>r.k)::numeric
                                  else s.value > (v_base->>r.k)::numeric end))
      on conflict (event_key) do nothing;
      v_new := v_new || jsonb_build_object(r.k, r.v);
    end if;
  end loop;
  if v_new is distinct from v_base then
    update public.press_state set record_base = v_new where id; -- WHERE obligatorio (pg_safeupdate)
  end if;

  -- Forma: solo si se cerró algún partido desde la última pasada.
  if not exists (select 1 from public.matches m, public.press_state ps
                  where m.published and m.finished and not m.cancelled
                    and m.voting_closes_at > ps.forma_check and m.voting_closes_at <= now()) then
    return;
  end if;
  update public.press_state set forma_check = now() where id;
  with lm as (
    select m.id from public.matches m
     where m.published and m.finished and not m.cancelled and public.results_visible(m.id)
     order by m.played_on desc, m.jornada desc nulls last, m.id desc limit 1
  ), fs as (
    select x.player_id, x.match_id, round(x.f)::int f,
           round(lag(x.f) over (partition by x.player_id order by x.ord))::int pf
      from public.form_series() x join public.players p on p.id = x.player_id and p.active and not p.pending
  )
  insert into public.news (event_key, kind, match_id, player_ids, params)
  select 'forma:' || fs.player_id || ':' || fs.match_id || ':' || t.t, 'forma', fs.match_id, array[fs.player_id],
         jsonb_build_object('type', t.t, 'form', fs.f, 'prev', fs.pf)
    from fs join lm on lm.id = fs.match_id
    join public.matches m on m.id = lm.id
    cross join public.press_state ps
    cross join lateral (select case when fs.f >= 85 and coalesce(fs.pf, 50) < 85 then 'on_fire'
                                    when fs.f < 15 and coalesce(fs.pf, 50) >= 15 then 'hundido' end t) t
   where t.t is not null and m.voting_closes_at > ps.forma_base
  on conflict (event_key) do nothing;
end $$;
revoke execute on function public.press_records_forma() from public, anon, authenticated;
