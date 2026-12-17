begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

insert into auth.users (id, email)
select ('ab000000-0000-0000-0000-00000000000' || n)::uuid, 'raja' || n || '@rajitapp.vercel.app'
  from generate_series(1, 4) n;
insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed)
select ('bb000000-0000-0000-0000-00000000000' || n)::uuid, ('ab000000-0000-0000-0000-00000000000' || n)::uuid,
       'raja' || n, 'Rajador ' || n, '{MC}', 'x/raja.png', true
  from generate_series(1, 4) n;
insert into public.matches (id, played_on, opponent, published, finished, kickoff, voting_closes_at, created_by)
select ('cb000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       current_date - n, 'Rival ' || n, true, true, '10:00', now() + interval '1 day',
       'bb000000-0000-0000-0000-000000000001'
  from generate_series(1, 11) n;
insert into public.attendance (match_id, player_id, role)
select ('cb000000-0000-0000-0000-' || lpad(m::text, 12, '0'))::uuid,
       ('bb000000-0000-0000-0000-00000000000' || p)::uuid, 'played'
  from generate_series(1, 11) m, generate_series(1, 4) p;

prepare rajador_vote(int, numeric, numeric, text) as
select public.submit_ballot(('cb000000-0000-0000-0000-' || lpad($1::text, 12, '0'))::uuid,
  jsonb_build_array(
    jsonb_build_object('target_id', 'bb000000-0000-0000-0000-000000000002', 'kind', 'player', 'score', $2),
    jsonb_build_object('target_id', 'bb000000-0000-0000-0000-000000000003', 'kind', 'player', 'score', $3),
    jsonb_build_object('target_id', 'bb000000-0000-0000-0000-000000000004', 'kind', 'player', 'score', 3.5,
                       'badges', case when $4 is null then '[]'::jsonb else jsonb_build_array($4) end)
  ), '{"mvp":"bb000000-0000-0000-0000-000000000002","dandy":"bb000000-0000-0000-0000-000000000003","vaya_dia":"bb000000-0000-0000-0000-000000000004"}');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ab000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok(format('execute rajador_vote(%s, -0.5, 3, null)', n), 'papeleta Rajador válida ' || n)
  from generate_series(1, 9) n;
select is((select count(*) from public.my_trophies(extract(year from current_date)::int)
  where key in ('saco_boxeo', 'diana') and unlocked_at is not null), 0::bigint, 'nueve notas no desbloquean ninguno');
select throws_ok($$execute rajador_vote(9, -2, 0, null)$$, '23505', 'ya votaste', 'una papeleta duplicada no se registra');
select throws_ok($$execute rajador_vote(10, -2, 0, 'chapa_inexistente')$$,
  'P0001', 'chapa inexistente', 'un error tras insertar el recibo revierte la papeleta');
reset role;
select is((select array[negative_count, low_count]::int[] from private.rajador_counts
  where voter_id = 'bb000000-0000-0000-0000-000000000001'),
  array[9, 9], 'negativas y 0–3 son categorías separadas; 3,5 y los intentos fallidos no cuentan');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"ab000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$execute rajador_vote(10, -2, 0, null)$$, 'décima nota negativa y décima nota de 0 a 3');
select is((select array_agg(label order by label) from public.my_trophies(extract(year from current_date)::int)
  where key in ('saco_boxeo', 'diana') and unlocked_at is not null),
  array['Rajador experto', 'Rajador novel'], 'los dos logros muestran sus nombres nuevos y se desbloquean a diez');
select lives_ok($$execute rajador_vote(11, -1, 2, null)$$, 'seguir votando después de los logros funciona');
select set_config('request.jwt.claims', '{"sub":"ab000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*) from public.my_trophies(extract(year from current_date)::int)
  where key in ('saco_boxeo', 'diana') and unlocked_at is not null), 0::bigint, 'el receptor no consigue logros por estas notas');
reset role;
select is((select array[negative_count, low_count]::int[] from private.rajador_counts
  where voter_id = 'bb000000-0000-0000-0000-000000000001'), array[10, 10], 'ambos acumulados tienen tope de 10');
select is((select count(*) from private.rajador_counts where voter_id <> 'bb000000-0000-0000-0000-000000000001'),
  0::bigint, 'solo se guarda un acumulado para quien puso las notas');

select * from finish();
rollback;
