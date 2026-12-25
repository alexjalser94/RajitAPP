-- 0135 La jornada pasa de única global (0007) a única por temporada: 2027/28 puede repetir J1.
-- La temporada depende de played_on y de las fechas de `seasons` (0098), así que no cabe un índice único:
-- se valida con triggers, tanto al tocar partidos como al mover temporadas. Un bloqueo asesor de transacción
-- serializa ambas comprobaciones (cada consulta posterior al bloqueo ve lo ya confirmado).
alter table public.matches drop constraint matches_jornada_key;

-- sync-calendar (service_role) empareja por (temporada, jornada).
grant execute on function public.season_windows() to service_role;

create function public.matches_jornada_unica()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.jornada is null then return null; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('public.matches.jornada'));
  if exists (select 1
               from (select 1) x
               left join public.season_of(new.played_on) s on true
               join public.matches m on m.played_on >= coalesce(s.lo, '-infinity') and m.played_on < coalesce(s.hi, 'infinity')
              where m.jornada = new.jornada and m.id <> new.id) then
    raise exception 'Ya existe un partido de la jornada % en esa temporada.', new.jornada using errcode = 'unique_violation';
  end if;
  return null;
end $$;
revoke execute on function public.matches_jornada_unica() from public, anon, authenticated;

create trigger matches_jornada_unica after insert or update of jornada, played_on on public.matches
  for each row execute function public.matches_jornada_unica();

create function public.seasons_jornada_unica()
returns trigger language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('public.matches.jornada'));
  select w.label, m.jornada into r
    from public.season_windows() w
    join public.matches m on m.played_on >= w.lo and m.played_on < w.hi
   where m.jornada is not null
   group by w.label, m.jornada having count(*) > 1
   order by w.label, m.jornada limit 1;
  -- Sin errcode unique_violation: admin_upsert_season lo traduciría como etiqueta repetida.
  if found then
    raise exception 'Con esas fechas la temporada % tendría dos partidos de la jornada %.', r.label, r.jornada;
  end if;
  return null;
end $$;
revoke execute on function public.seasons_jornada_unica() from public, anon, authenticated;

create trigger seasons_jornada_unica after insert or update or delete on public.seasons
  for each statement execute function public.seasons_jornada_unica();
