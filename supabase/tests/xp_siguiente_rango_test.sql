begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- 0167: siguiente rango en los bordes 89/90/99/100 y al cambiar de prestigio. p1 mira el perfil de p2 (así no hay xp_sync).
create function pg_temp.pl(i int) returns uuid language sql immutable as
  $$ select ('b1670000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
insert into auth.users (id, email)
  select ('a1670000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'xp167_' || i || '@rajitapp.vercel.app'
    from generate_series(1, 2) i;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
  select pg_temp.pl(i), ('a1670000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'xp167_' || i, 'XP ' || i,
         '{MC}'::public.player_position[], 'x/a.png', true
    from generate_series(1, 2) i;
select set_config('request.jwt.claims', '{"sub":"a1670000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.xp_entries (player_id, key, rule, family, amount) values (pg_temp.pl(2), 't', 'xp_play', 'participacion', 0);

create function pg_temp.sig(p_xp int) returns text language plpgsql as $$
declare j jsonb;
begin
  update public.xp_entries set amount = p_xp where player_id = pg_temp.pl(2) and key = 't';
  j := public.xp_profile(pg_temp.pl(2));
  return concat_ws(' ', j->>'prestige', j->>'level', j->>'next_rank', j->>'next_rank_level');
end $$;

-- T(L) = 100(L-1) + 2(L-1)(L-2): T(89) 24112, T(90) 24564, T(99) 28812, T(100) 29304.
select is(pg_temp.sig(24112), '0 89 semidios_rajadas 90', 'nivel 89');
select is(pg_temp.sig(24564), '0 90 dios_rajitapp 100', 'nivel 90');
select is(pg_temp.sig(28812), '0 99 dios_rajitapp 100', 'nivel 99');
select is(pg_temp.sig(29303), '0 99 dios_rajitapp 100', 'último XP del ciclo');
select is(pg_temp.sig(29304), '1 1 recogepelotas 5', 'primer prestigio: vuelve a empezar');
select is(pg_temp.sig(29304 + 24564), '1 90 dios_rajitapp 100', 'nivel 90 con prestigio');
select is(pg_temp.sig(29304 * 10 + 28812), '10 99 dios_rajitapp 100', 'prestigio 10, nivel 99');
select is(pg_temp.sig(29304 * 11), '10 100', 'nivel 100 máximo: sin siguiente rango');

select * from finish();
rollback;
