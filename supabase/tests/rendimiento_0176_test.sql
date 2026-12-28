begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

-- 0176: my_notifications y records_danger dan lo mismo que las versiones de 0010 y 0145, copiadas aquí como referencia.
create function pg_temp.old_notifications()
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


create function pg_temp.old_danger() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare v_res jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  perform public.records_book_cached(); -- refresca la copia si ha caducado

  with rw as materialized (
    select r.key, r.player_id, r.mo, r.season_id, r.value, d.grain, d.section
      from public.record_rows r
      join public.record_defs() d on d.key = r.key and not d.minor and d.grain in ('R', 'H')
     where d.key not in ('retos_balance', 'retos_perdida', 'dt_pct_victorias') -- ni euros ni porcentajes
  ), last as (
    select max(r.mo) mo from public.record_rows r
  ), played as (
    select r.player_id, max(r.mo) mo from public.record_rows r where r.key = 'partidos_total' group by r.player_id
  ), now_ as (
    -- Total vigente (H) o último tramo (R) de cada uno.
    select distinct on (rw.key, rw.player_id) rw.* from rw order by rw.key, rw.player_id, rw.mo desc
  ), top as (
    select rw.key, max(rw.value) v from rw group by rw.key
  ), c as (
    select n.key, n.player_id, n.value, t.v record, t.v - n.value distance,
           n.grain = 'R' and coalesce(p.mo < l.mo, false) and n.section not in ('asistencia', 'dt') paused
      from now_ n
      join top t on t.key = n.key
     cross join last l
      left join played p on p.player_id = n.player_id
     where t.v >= 3 and case
       when n.grain = 'H' then t.v - n.value between 1 and 2
       else
         n.season_id is not distinct from (select s.id from public.current_season() s)
         -- Racha viva: equipo, DT y asistencia, en el último partido; el resto, en el último que jugó (una ausencia pausa).
         and case when n.player_id is null or n.section in ('asistencia', 'dt') then n.mo = l.mo
                  else n.mo = p.mo and l.mo - p.mo <= 1 end
         and (t.v - n.value = 1
              or (n.value = t.v and exists (select 1 from rw o
                   where o.key = n.key and o.value = t.v and o.player_id <> n.player_id)))
     end
  )
  select coalesce(jsonb_agg(to_jsonb(x) order by x.distance, x.record desc, x.key, x.player_id), '[]') into v_res
    from (select c.key, c.player_id, c.value, c.record, c.distance, c.paused from c
           order by c.distance, c.record desc, c.key, c.player_id limit 5) x;
  return v_res;
end $$;

create function pg_temp.p(n int) returns uuid language sql immutable as $$ select ('b1760000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.m(n int) returns uuid language sql immutable as $$ select ('c1760000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
select ('a1760000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 't176_' || n || '@x.test' from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select pg_temp.p(n), ('a1760000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 't176_' || n, 'T176' || n, '{MC}', 'x/a.png', true
  from generate_series(1, 4) n;

-- Avisos de p1. M1 y M6 con todos los recibos; M2-M4 sin el de p4; M5 media positiva; M7 con 2 recibos; M8 con 2 notas.
insert into public.matches (id, played_on, opponent, published, voting_closes_at, created_by)
select pg_temp.m(i), current_date - 20 + i, 'R176_' || i, true, now() - interval '1 hour', pg_temp.p(1) from generate_series(1, 8) i;
insert into public.attendance (match_id, player_id, role)
select pg_temp.m(i), pg_temp.p(n), 'played' from generate_series(1, 8) i, generate_series(1, 4) n where n <= 3 or i in (2, 3, 4);
insert into public.ballots (match_id, voter_id)
select pg_temp.m(i), pg_temp.p(n) from generate_series(1, 8) i, generate_series(1, 3) n where i <> 7 or n <= 2;
insert into public.ratings (match_id, target_id, kind, score)
select pg_temp.m(i), pg_temp.p(1), 'player', case when i = 5 then 6 else -2 end
  from generate_series(1, 8) i, generate_series(1, 3) n where i <> 8 or n <= 2;
insert into public.notifications (player_id, kind, match_id, created_at, read_at)
select pg_temp.p(1), k, pg_temp.m(i), now() - make_interval(days => 10 - i), case when i = 4 then now() end
  from (values (3, 'rajada'), (4, 'rajada'), (5, 'rajada'), (6, 'resultados'), (7, 'rajada'), (8, 'rajada')) v(i, k);
select set_config('request.jwt.claims', '{"sub":"a1760000-0000-0000-0000-000000000001","role":"authenticated"}', true);

create temp table new_out as select x.* from public.my_notifications() with ordinality x(id, kind, match_id, opponent, played_on, o);
create temp table new_rows as select n.kind, n.match_id, n.read_at from public.notifications n where n.player_id = pg_temp.p(1);
select results_eq($$select opponent, kind from new_out order by opponent, kind$$,
  $$values ('R176_1', 'rajada'), ('R176_3', 'rajada'), ('R176_6', 'rajada'), ('R176_6', 'resultados')$$,
  'avisos: solo partidos visibles, con k notas y media negativa');
select is((select string_agg(opponent, ',' order by o) from new_out where o <= 2), 'R176_3,R176_6', 'avisos: por antigüedad');
select is((select count(*)::int from public.my_notifications()), 4, 'avisos: repetir la llamada no duplica');
-- Se quita lo insertado para que la referencia parta de lo mismo.
delete from public.notifications where player_id = pg_temp.p(1) and created_at = now();
create temp table old_out as select * from pg_temp.old_notifications();
select set_eq($$select kind, match_id, opponent, played_on from new_out$$, $$select kind, match_id, opponent, played_on from old_out$$,
  'avisos: misma salida que 0010');
select set_eq($$select * from new_rows$$, $$select n.kind, n.match_id, n.read_at from public.notifications n where n.player_id = pg_temp.p(1)$$,
  'avisos: mismas filas guardadas que 0010');
select set_config('request.jwt.claims', '{"sub":"a1760000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.my_notifications()), 0, 'avisos: sin medias negativas, ninguno');

-- Récords: copia puesta a mano (at = now() evita que se recalcule). Último partido: mo 10; p3 falta a él.
delete from public.record_rows where key is not null;
update public.records_cache set at = now() where id = 1;
insert into public.record_rows (key, player_id, match_id, mo, season_id, value)
select k, pg_temp.p(n), pg_temp.m(1), mo, (select s.id from public.current_season() s), v from (values
  ('partidos_total', 1, 10, 10), ('partidos_total', 2, 10, 10), ('partidos_total', 3, 9, 5),
  ('racha_goles', 1, 10, 3), ('racha_goles', 2, 10, 3),                              -- empate de dos
  ('racha_asistencias', 1, 5, 3), ('racha_asistencias', 1, 10, 3),                   -- se iguala a sí mismo: no
  ('racha_victorias', null, 10, 3), ('racha_victorias', 1, 10, 3),                   -- el equipo no cuenta como otro
  ('racha_dandy', 2, 2, 4), ('racha_dandy', 2, 8, 1), ('racha_dandy', 1, 10, 4),     -- iguala una marca antigua de otro
  ('racha_nota_alta', 1, 3, 5), ('racha_nota_alta', 3, 9, 4),                        -- a 1, en pausa
  ('racha_mvp', 1, 4, 3), ('racha_mvp', 2, 10, 2)                                    -- a 1
) x(k, n, mo, v);
create function pg_temp.txt(j jsonb) returns text language sql as $$
  select string_agg(concat_ws(':', e->>'key', right(e->>'player_id', 1), e->>'distance', e->>'paused'), ' ' order by o)
    from jsonb_array_elements(j) with ordinality t(e, o) $$;
select is(pg_temp.txt(public.records_danger()),
  'racha_dandy:1:0:false racha_goles:1:0:false racha_goles:2:0:false racha_nota_alta:3:1:true racha_mvp:2:1:false',
  'récords: empates, distancia, pausa y orden');
select is(public.records_danger(), pg_temp.old_danger(), 'récords: igual que 0145');
insert into public.record_rows (key, player_id, match_id, mo, season_id, value)
select 'mvp_total', pg_temp.p(n), pg_temp.m(1), 10, null, v from (values (1, 9), (2, 8), (3, 7)) x(n, v);
select is(jsonb_array_length(public.records_danger()), 5, 'récords: límite de 5');
select is(public.records_danger(), pg_temp.old_danger(), 'récords: igual que 0145 con más de 5 candidatos');
delete from public.record_rows where key is not null;
select is(public.records_danger(), '[]'::jsonb, 'récords: sin datos, lista vacía');

select is((select array_length(string_to_array(prosrc, 'stat_rows('), 1) - 1 from pg_proc
            where oid = 'public.my_notifications()'::regprocedure), 1, 'stat_rows se evalúa una vez');
select ok((select bool_and(prosecdef and provolatile = 'v' and proconfig = array['search_path=""']) from pg_proc
            where oid in ('public.my_notifications()'::regprocedure, 'public.records_danger()'::regprocedure)),
  'security definer, volatile y search_path vacío');
select ok(has_function_privilege('authenticated', 'public.my_notifications()', 'execute')
          and has_function_privilege('authenticated', 'public.records_danger()', 'execute'), 'los miembros conservan el acceso');
select ok(not has_function_privilege('anon', 'public.my_notifications()', 'execute')
          and not has_function_privilege('anon', 'public.records_danger()', 'execute'), 'anon sigue sin acceso');

select * from finish();
rollback;
