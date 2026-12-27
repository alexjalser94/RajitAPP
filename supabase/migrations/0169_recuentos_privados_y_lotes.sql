-- 0169 (v1.0.70): dos fugas de quién vota que dejaba 0168. Sin excepciones de anonimato.
-- 1. Los recuentos públicos de trofeos (récords, mensual y Museo) contaban los privados, `xp_voter` incluido.
-- 2. El lote de votos ya abonado se deducía de xp_entries: uno sin votos propios de su temporada podía repetirse suelto.

-- 1. Recuentos sin trofeos privados. Se parchea la definición vigente (0143, 0142 y 0147): solo cambia el origen.
-- Quien vuelva a copiar esas funciones debe conservar `not k.private`.
do $$
declare
  r record;
  v_def text;
begin
  for r in
    select * from (values
      ('public.record_rows_calc()', 'from public.player_trophies t join lm on '),
      ('public.month_awards(date)', 'select ''coleccionista'', t.player_id, count(*)::numeric from public.player_trophies t'),
      ('public.museum_compute(integer)', 'from w cross join public.player_trophies t join ok on ')) v(fn, old)
  loop
    v_def := pg_get_functiondef(r.fn::regprocedure);
    if (length(v_def) - length(replace(v_def, r.old, ''))) <> length(r.old) then
      raise exception '0169: % no tiene la forma esperada', r.fn;
    end if;
    execute replace(v_def, r.old, replace(r.old, 'public.player_trophies t',
      'public.player_trophies t join public.trophies k on k.key = t.trophy_key and not k.private'));
  end loop;
end $$;

-- 2. Lotes de votos liquidados, aunque salieran vacíos. Solo la temporada: ni jugadores, ni recuentos, ni fecha.
create table public.xp_vote_lots (
  season_id smallint primary key references public.seasons (id) on delete cascade
);
alter table public.xp_vote_lots enable row level security;
revoke all on public.xp_vote_lots from public, anon, authenticated;

-- Lotes pendientes de abonar: temporada acabada (pasó su último día y no queda nada por jugar o votar desde el fin de la
-- anterior) y nunca liquidada. Su ventana es (fin anterior, fin], no [lo, hi): incluye los amistosos de verano.
create function public.xp_vote_lots_pending()
returns table (id smallint, ends_on date)
language sql stable security definer set search_path = '' as $$
  select w.id, w.ends_on
    from (select s.id, s.ends_on, coalesce(lag(s.ends_on) over (order by s.ends_on), '-infinity') prev from public.seasons s) w
   where w.ends_on < current_date
     and not exists (select 1 from public.matches m
           where not m.cancelled and m.played_on > w.prev and m.played_on <= w.ends_on
             and (not m.finished or coalesce(m.voting_closes_at > now(), false)))
     -- Un lote arrastra todo lo anterior a su fin: tras él, a una temporada más antigua solo le quedan votos sueltos.
     and not exists (select 1 from public.xp_vote_lots l join public.seasons s on s.id = l.season_id where s.ends_on >= w.ends_on)
     -- Por si se borró la temporada liquidada y se volvió a crear.
     and not exists (select 1 from public.xp_entries x
           where x.rule = 'xp_vote' and x.voided_at is null and x.effective_on > w.prev and x.effective_on <= w.ends_on)
$$;
revoke all on function public.xp_vote_lots_pending() from public, anon, authenticated;

-- xp_expected: = 0168 salvo que los lotes pendientes salen de xp_vote_lots_pending().
do $$
declare
  v_def text := pg_get_functiondef('public.xp_expected()'::regprocedure);
  v_new text := regexp_replace(v_def, 'lot as materialized \(.*?\), sg as materialized',
    'lot as materialized (select p.id, p.ends_on from public.xp_vote_lots_pending() p' || chr(10) || '  ), sg as materialized');
begin
  if v_new = v_def then raise exception '0169: xp_expected no tiene la forma esperada'; end if;
  execute v_new;
end $$;

-- xp_sync: = 0158 y además cierra los lotes. En la misma sentencia que los abona: mismos pendientes, misma foto.
create or replace function public.xp_sync() returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  -- Sin sesión de miembro las fuentes salen vacías y se anularía todo.
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('xp_sync', 0)) then return; end if;
  update public.xp_state set at = now() where id and at < now() - interval '3 minutes';
  if not found then return; end if;
  with e as materialized (select * from public.xp_expected()
  ), lots as (
    insert into public.xp_vote_lots (season_id) select p.id from public.xp_vote_lots_pending() p on conflict do nothing
  ), up as (
    insert into public.xp_entries as x (player_id, key, rule, family, amount, match_id, season_id, effective_on, trophy_key, grade)
    select e.player_id, e.key, e.rule, e.family, e.amount, e.match_id, e.season_id, e.effective_on, e.trophy_key, e.grade from e
    on conflict (player_id, key) do update
      set rule = excluded.rule, family = excluded.family, amount = excluded.amount, match_id = excluded.match_id,
          season_id = excluded.season_id, effective_on = excluded.effective_on, voided_at = null, updated_at = now(),
          revision = x.revision + (x.amount <> excluded.amount)::int
      where (x.rule, x.family, x.amount, x.match_id, x.season_id, x.effective_on, x.voided_at)
            is distinct from (excluded.rule, excluded.family, excluded.amount, excluded.match_id, excluded.season_id,
                              excluded.effective_on, null::timestamptz)
  )
  update public.xp_entries x set voided_at = now(), updated_at = now()
   where x.voided_at is null
     and x.player_id in (select p.id from public.players p where p.active and not p.pending)
     and not exists (select 1 from e where e.player_id = x.player_id and e.key = x.key);
end $$;

-- Lotes ya liquidados antes de esta migración: con votos en su ventana, con votos arrastrados (season_id = la del lote) o
-- vacíos (la temporada ya estaba cerrada en la última sincronización). En la duda, liquidado: sus votos van con el siguiente.
insert into public.xp_vote_lots (season_id)
select w.id
  from (select s.id, s.ends_on, coalesce(lag(s.ends_on) over (order by s.ends_on), '-infinity') prev from public.seasons s) w
  cross join public.xp_state st
 where w.ends_on < current_date
   and (exists (select 1 from public.xp_entries x
                 where x.rule = 'xp_vote' and x.voided_at is null
                   and (x.season_id = w.id or (x.effective_on > w.prev and x.effective_on <= w.ends_on)))
        or (w.ends_on < (st.at at time zone 'Europe/Madrid')::date
            and not exists (select 1 from public.matches m
                  where not m.cancelled and m.played_on > w.prev and m.played_on <= w.ends_on
                    and (not m.finished or coalesce(m.voting_closes_at > st.at, false)))));

-- 3. Lo ya calculado. Solo cambian los premios de coleccionista que contaron `xp_voter`: ninguno paga euros, y el resto
-- del mes o de la temporada queda como se congeló. Sin handler a propósito: si falla, se deshace entera.
set local statement_timeout = 0;
do $$
declare
  v_uid uuid := (select p.user_id from public.players p
                  where p.active and p.is_admin and p.profile_completed and p.user_id is not null
                  order by p.created_at limit 1);
begin
  if v_uid is null then return; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);

  update public.month_award_results r
     set awards = (select coalesce(jsonb_agg(z.a order by z.a->>'key'), '[]')
                     from (select a from jsonb_array_elements(r.awards) a where a->>'key' <> 'coleccionista'
                           union all
                           select a from jsonb_array_elements(public.month_awards(r.month)->'awards') a
                            where a->>'key' = 'coleccionista') z)
   where r.awards @> '[{"key": "coleccionista"}]'
     and exists (select 1 from public.player_trophies t
                  where t.trophy_key = 'xp_voter' and date_trunc('month', t.unlocked_at at time zone 'Europe/Madrid')::date = r.month);

  update public.records_cache set at = '-infinity' where id = 1;
  perform public.records_cache_refresh();
  -- La base de noticias baja con el recuento: ni noticia falsa ahora ni récord callado después.
  update public.press_state ps
     set record_base = ps.record_base || jsonb_build_object('trofeos_total', e->'value')
    from public.records_cache c cross join jsonb_array_elements(c.j) e
   where ps.id and c.id = 1 and e->>'key' = 'trofeos_total' and e->>'times_broken' is not null
     and ps.record_base ? 'trofeos_total';

  update public.season_award_results r
     set winner_ids = q.winner_ids, nominee_ids = q.nominee_ids, metric = q.metric
    from (select s.id, c.winner_ids, c.nominee_ids, c.metric
            from public.seasons s
            cross join lateral public.season_window(s.id::int) w
            cross join lateral public.museum_compute(s.id::int) c
           where c.award_key = 'coleccionista_ano'
             and exists (select 1 from public.player_trophies t
                          where t.trophy_key = 'xp_voter'
                            and (t.unlocked_at at time zone 'Europe/Madrid')::date between w.d_from and w.d_to)) q
   where r.season_id = q.id and r.award_key = 'coleccionista_ano' and r.source = 'auto';

  perform set_config('request.jwt.claims', '{}', true);
end $$;
