begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 0175: las pantallas leen; progress_cron calcula cuando cambian los datos.
select ok(has_function_privilege('authenticated', 'public.my_trophies_saved()', 'execute')
          and not has_function_privilege('anon', 'public.my_trophies_saved()', 'execute'), 'my_trophies_saved solo para miembros');
select ok((select prosecdef and provolatile = 's' and proconfig @> array['search_path=""'] from pg_proc
            where oid = 'public.my_trophies_saved()'::regprocedure), 'definer, stable y search_path vacío');
select ok((select proconfig @> array['statement_timeout=30s'] from pg_proc where oid = 'public.progress_cron(text)'::regprocedure),
          'progress_cron con statement_timeout = 30s');

-- Solo los jugadores del test: la pasada recorre a todos los activos.
update public.players set active = false where id is not null;
insert into auth.users (id, email) values ('b1750000-0000-0000-0000-0000000000a1', 't175a@x.test'), ('b1750000-0000-0000-0000-0000000000a2', 't175b@x.test');
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin) values
  ('b1750000-0000-0000-0000-000000000001', 'b1750000-0000-0000-0000-0000000000a1', 't175_a', 'A', '{MC}', 'x/a.png', true, true),
  ('b1750000-0000-0000-0000-000000000002', 'b1750000-0000-0000-0000-0000000000a2', 't175_b', 'B', '{MC}', 'x/a.png', true, false);
insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
values ('b1750000-0000-0000-0000-0000000000c1', current_date - 3, '12:00', 't175', true, true, 5, 0, now() - interval '1 day');
insert into public.attendance (match_id, player_id, role)
values ('b1750000-0000-0000-0000-0000000000c1', 'b1750000-0000-0000-0000-000000000002', 'played');
insert into public.match_reports (match_id, player_id) values ('b1750000-0000-0000-0000-0000000000c1', 'b1750000-0000-0000-0000-000000000002');

create function pg_temp.pasada() returns int language plpgsql as $$
declare i int := 0;
begin
  while i < 40 loop i := i + 1; exit when not public.progress_cron('trofeos'); end loop;
  perform set_config('request.jwt.claim.sub', '', true); -- el cron deja puesto el admin
  perform set_config('request.jwt.claims', '{"sub":"b1750000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
  return i;
end $$;
create function pg_temp.tiene(k text) returns bool language sql as
  $$select exists (select 1 from public.player_trophies where player_id = 'b1750000-0000-0000-0000-000000000002' and trophy_key = k)$$;

select set_config('request.jwt.claims', '{"sub":"b1750000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
select is((select count(*) from public.my_trophies_saved()), (select count(*) from public.trophies), 'la vitrina trae todo el catálogo');
select ok(not exists (select 1 from public.player_trophies where player_id = 'b1750000-0000-0000-0000-000000000002'), 'leer la vitrina no concede nada');
select is((select count(*) from public.my_trophies_saved() where key like 'secreto\_%' and (label <> 'Trofeo secreto' or descripcion <> '' or mode is not null)), 0::bigint, 'secretos enmascarados');
select is((select count(*) from public.my_trophies_saved() s join public.trophies t using (key) where t.secret), 0::bigint, 'ninguna clave secreta sin conseguir');

select cmp_ok(pg_temp.pasada(), '<', 40, 'la pasada termina');
select ok(not pg_temp.tiene('bocas'), 'sin roja no hay bocas');
select is(pg_temp.pasada(), 1, 'sin cambios: una llamada y nada que hacer');

-- Récords: una visita con la copia caducada por tiempo no la rehace.
update public.records_cache set at = now() - interval '1 hour', j = '["t175"]' where id = 1;
select is(public.records_book_cached(), '["t175"]'::jsonb, 'la visita sirve la copia');
select is((select at from public.records_cache where id = 1), now() - interval '1 hour', 'y no la refresca');

-- Informe corregido el mismo día: se recalcula y sale el sobre.
select public.mark_trophies_seen(array(select key from public.unseen_trophies()));
update public.match_reports set red_card = true, red_reason = 'hablar' where match_id = 'b1750000-0000-0000-0000-0000000000c1';
update public.player_progress set trophies_at = now() - interval '1 second', grant_at = now() - interval '2 seconds' where player_id is not null; -- en el test now() no avanza
select cmp_ok(pg_temp.pasada(), '>', 1, 'informe cambiado: vuelve a calcular');
select ok(pg_temp.tiene('bocas'), 'trofeo nuevo concedido');
select ok(exists (select 1 from public.unseen_trophies() where key = 'bocas'), 'y pendiente en el sobre');
select isnt((select unlocked_at from public.my_trophies_saved() where key = 'bocas'), null, 'la vitrina lo enseña');
select isnt((select j from public.records_cache where id = 1), '["t175"]'::jsonb, 'los récords se rehacen en la misma pasada');

-- El cierre de la votación también cuenta, sin que nadie toque el partido.
create temp table sig as select trophies_sig s from public.press_state;
update public.matches set voting_closes_at = now() + interval '1 day' where id = 'b1750000-0000-0000-0000-0000000000c1';
select pg_temp.pasada();
select isnt((select trophies_sig from public.press_state), (select s from sig), 'votación reabierta: huella distinta');

select set_config('request.jwt.claims', '{"sub":"b1750000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select is((select count(*) from public.my_trophies_saved()), 0::bigint, 'quien no es miembro no ve nada');
set local role anon;
select throws_ok('select * from public.my_trophies_saved()', '42501', null, 'anon no la ejecuta');

select * from finish();
rollback;
