begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

-- 0057: invitaciones reutilizables. 5 usuarios sin jugador.
insert into auth.users (id, email)
select ('a5700000-0000-0000-0000-00000000000' || n)::uuid, 'ri' || n || '@rajitapp.vercel.app' from generate_series(1, 5) n;
insert into public.invites (code, expires_at, is_admin, reusable) values
  ('RI-ADMIN-0001', now() + interval '1 year', true, true),
  ('RI-PLAYER-001', now() + interval '1 year', false, true),
  ('RI-EXPIRED-01', now() - interval '1 minute', false, true),
  ('RI-SINGLE-001', now() + interval '1 day', false, false);

select throws_ok($$insert into public.invites (code, expires_at, reusable, player_id)
  values ('RI-BAD-00001', now() + interval '1 day', true, gen_random_uuid())$$,
  '23514', null, 'reutilizable no admite player_id');

create function pg_temp.redeem(p_n int, p_code text) returns uuid language plpgsql as $$
declare v uuid;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"a5700000-0000-0000-0000-00000000000' || p_n || '","role":"authenticated"}', true);
  set local role authenticated;
  v := public.redeem_invite(p_code, 'RI' || p_n);
  reset role;
  return v;
exception when others then reset role; raise;
end $$;

select lives_ok($$select pg_temp.redeem(1, 'RI-ADMIN-0001')$$, 'admin 1 canjea el enlace de admin');
select lives_ok($$select pg_temp.redeem(2, 'RI-ADMIN-0001')$$, 'admin 2 canjea el mismo enlace');
select lives_ok($$select pg_temp.redeem(3, 'RI-PLAYER-001')$$, 'jugador 3 canjea el enlace de jugador');
select is((select array_agg(is_admin order by username) from public.players where username like 'ri_'),
  array[true, true, false], 'jugadores distintos con el rol de cada enlace');
select is((select count(*)::int from public.invites
            where code in ('RI-ADMIN-0001', 'RI-PLAYER-001') and used_at is null and used_by is null),
  2, 'la reutilizable no se marca como usada');
select throws_ok($$select pg_temp.redeem(1, 'RI-PLAYER-001')$$, 'P0001', 'ya tienes jugador',
  'el mismo usuario no canjea dos veces');
select throws_ok($$select pg_temp.redeem(4, 'RI-EXPIRED-01')$$, 'P0001', 'invitacion invalida o caducada',
  'reutilizable caducada rechazada');
select lives_ok($$select pg_temp.redeem(4, 'RI-SINGLE-001')$$, 'un solo uso: primer canje');
select throws_ok($$select pg_temp.redeem(5, 'RI-SINGLE-001')$$, 'P0001', 'invitacion invalida o caducada',
  'un solo uso: segundo canje rechazado');
select ok(has_function_privilege('authenticated', 'public.redeem_invite(text, text)', 'execute')
          and not has_function_privilege('anon', 'public.redeem_invite(text, text)', 'execute'),
  'permisos de redeem_invite sin cambios');

select * from finish();
rollback;
