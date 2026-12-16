-- RajitAPP 0008: notas de -2 a 10, notificaciones ("rajada") y trofeos de temporada.
-- Anonimato: nada aqui lee ratings/award_votes/month_votes; todo sale de stat_rows() (umbral k incluido).

-- (A) Nota -2..10 en pasos de 0.5 (numeric(3,1) admite -2.0). Se localiza el check por definicion.
do $$
declare c text;
begin
  for c in select conname from pg_constraint
            where conrelid = 'public.ratings'::regclass and contype = 'c'
              and pg_get_constraintdef(oid) like '%score%' loop
    execute format('alter table public.ratings drop constraint %I', c);
  end loop;
end $$;
alter table public.ratings add constraint ratings_score_check
  check (score between -2 and 10 and score * 2 = floor(score * 2));

create or replace function public.submit_ballot(p_match uuid, p_ratings jsonb, p_awards jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := public.me();
  v_m public.matches;
  v_expected uuid[];
  v_got uuid[];
begin
  if v_me is null or not public.is_member() then
    raise exception 'no eres miembro con perfil completo' using errcode = '42501';
  end if;

  select * into v_m from public.matches where id = p_match;
  if not found or not v_m.published then
    raise exception 'partido no disponible';
  end if;
  if now() >= v_m.voting_closes_at then
    raise exception 'votacion cerrada';
  end if;
  if not exists (select 1 from public.attendance where match_id = p_match and player_id = v_me) then
    raise exception 'no asististe al partido';
  end if;
  if jsonb_typeof(p_ratings) is distinct from 'array' or jsonb_typeof(p_awards) is distinct from 'object' then
    raise exception 'formato invalido';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where e->>'kind' is null or e->>'kind' not in ('player', 'coach')) then
    raise exception 'kind invalido';
  end if;

  -- Jugadores: exactamente los 'played' menos yo, una vez cada uno (lesionados no puntuables).
  select coalesce(array_agg(player_id order by player_id), '{}') into v_expected
    from public.attendance where match_id = p_match and role = 'played' and player_id <> v_me;
  select coalesce(array_agg((e->>'target_id')::uuid order by (e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'player';
  if v_got is distinct from v_expected then
    raise exception 'debes puntuar una vez a cada jugador que jugo, sin incluirte';
  end if;

  -- DT: obligatorio si existe y no soy yo.
  select coalesce(array_agg((e->>'target_id')::uuid), '{}') into v_got
    from jsonb_array_elements(p_ratings) e where e->>'kind' = 'coach';
  if v_got is distinct from (case when v_m.coach_player_id is null or v_m.coach_player_id = v_me
                                  then '{}'::uuid[] else array[v_m.coach_player_id] end) then
    raise exception 'puntuacion de DT invalida';
  end if;

  -- Nota sobre el valor original (antes del redondeo de numeric(3,1)): -2..10 en pasos de 0.5.
  if exists (select 1 from jsonb_array_elements(p_ratings) e
             where jsonb_typeof(e->'score') is distinct from 'number'
                or (e->>'score')::numeric not between -2 and 10
                or mod((e->>'score')::numeric * 2, 1) <> 0) then
    raise exception 'nota invalida: -2 a 10 en pasos de 0.5';
  end if;

  -- Premios: los tres, cada uno a un jugador que jugo (no a uno mismo).
  if (select count(*) from jsonb_object_keys(p_awards)) <> 3
     or not (p_awards ?& array['mvp', 'dandy', 'vaya_dia']) then
    raise exception 'premios invalidos: mvp, dandy y vaya_dia';
  end if;
  if exists (select 1 from jsonb_each_text(p_awards) a
             where a.value::uuid = v_me
                or not exists (select 1 from public.attendance t
                               where t.match_id = p_match and t.role = 'played' and t.player_id = a.value::uuid)) then
    raise exception 'premio a un jugador no valido';
  end if;

  -- Recibo PRIMERO: la PK serializa votos concurrentes del mismo jugador.
  begin
    insert into public.ballots (match_id, voter_id) values (p_match, v_me);
  exception when unique_violation then
    raise exception 'ya votaste' using errcode = '23505';
  end;

  -- Insignias (tipo correcto, DT sin insignias) y comentario <=280 los valida la tabla/trigger.
  insert into public.ratings (match_id, target_id, kind, score, comment, pos_badge, neg_badge)
  select p_match, (e->>'target_id')::uuid, (e->>'kind')::public.rating_kind, (e->>'score')::numeric,
         nullif(btrim(e->>'comment'), ''), e->>'pos_badge', e->>'neg_badge'
    from jsonb_array_elements(p_ratings) e;

  insert into public.award_votes (match_id, award, target_id)
  select p_match, a.key::public.award, a.value::uuid from jsonb_each_text(p_awards) a;
end $$;

-- (B) Notificaciones in-app. Sin voto ni autor: solo "tu media en el partido X fue negativa".
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.players on delete cascade,
  kind text not null,
  match_id uuid not null references public.matches on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  unique (player_id, kind, match_id)
);
alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;

-- Rajada: partido visible, TODOS los asistentes con perfil han votado (recibos >= votantes)
-- y la media del jugador en ese partido (stat_rows) es negativa.
create function public.my_notifications()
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
   order by n.created_at;
end $$;

create function public.mark_notification_read(p_id uuid) returns void
language sql volatile security definer set search_path = '' as $$
  update public.notifications set read_at = now()
   where id = p_id and player_id = public.me() and read_at is null
$$;

-- (C) Trofeos.
create table public.trophies (
  key text primary key,
  label text not null,
  emoji text not null,
  descripcion text not null,
  sort smallint not null default 0
);
create table public.player_trophies (
  player_id uuid not null references public.players on delete cascade,
  trophy_key text not null references public.trophies,
  unlocked_at timestamptz not null default now(),
  primary key (player_id, trophy_key)
);
alter table public.trophies enable row level security;
alter table public.player_trophies enable row level security;
revoke all on public.trophies, public.player_trophies from anon, authenticated;

insert into public.trophies (key, label, emoji, descripcion, sort) values
  ('debutante',  'Debutante',        '🐣', 'Tu primer partido valorado', 1),
  ('fijo_5',     'Fijo x5',          '🧱', '5 partidos jugados en la temporada', 2),
  ('fijo_10',    'Fijo x10',         '🛡️', '10 partidos jugados en la temporada', 3),
  ('fijo_20',    'Fijo x20',         '🏛️', '20 partidos jugados en la temporada', 4),
  ('notable',    'Notable',          '📈', 'Media de temporada de 8 o más', 5),
  ('mvp_1',      'Primer MVP',       '🏆', 'Ganar un MVP', 6),
  ('mvp_3',      'Triple MVP',       '👑', 'Ganar 3 MVP en la temporada', 7),
  ('racha_7',    'En racha',         '🔥', '3 partidos seguidos con nota de 7 o más', 8),
  ('vaya_dia_1', 'Vaya día',         '🤦', 'Ganar un "Vaya día"', 9),
  ('rajado',     'Rajado',           '🗡️', 'Recibir una puñalada: media negativa con todos los votos', 10);

-- Evalua y desbloquea (idempotente); devuelve catalogo con fecha de desbloqueo (null = bloqueado).
create function public.my_trophies(p_year int)
returns table (key text, label text, emoji text, descripcion text, unlocked_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then return; end if;
  perform public.my_notifications();
  insert into public.player_trophies (player_id, trophy_key)
  with s as (
    select * from public.stat_rows()
     where target_id = v_me and extract(year from played_on) = p_year
  ), streak as (
    select min(avg_score) over (order by played_on, match_id rows between 2 preceding and current row) mn,
           count(*) over (order by played_on, match_id rows between 2 preceding and current row) c
      from s
  ), st as (
    select (select count(*) from s) rated,
           (select count(*) from public.attendance a join public.matches m on m.id = a.match_id
             where a.player_id = v_me and a.role = 'played' and m.published
               and extract(year from m.played_on) = p_year) played,
           (select avg(avg_score) from s) avg,
           (select count(*) from s where mvp) mvps,
           (select count(*) from s where vaya_dia) vds,
           exists (select 1 from streak where c = 3 and mn >= 7) racha,
           exists (select 1 from public.notifications where player_id = v_me and kind = 'rajada') rajado
  )
  select v_me, t.k from st, lateral (values
    ('debutante', st.rated >= 1), ('fijo_5', st.played >= 5), ('fijo_10', st.played >= 10),
    ('fijo_20', st.played >= 20), ('notable', coalesce(st.avg, 0) >= 8), ('mvp_1', st.mvps >= 1),
    ('mvp_3', st.mvps >= 3), ('racha_7', st.racha), ('vaya_dia_1', st.vds >= 1), ('rajado', st.rajado)
  ) t(k, ok) where t.ok
  on conflict do nothing;
  return query
  select t.key, t.label, t.emoji, t.descripcion, pt.unlocked_at
    from public.trophies t
    left join public.player_trophies pt on pt.trophy_key = t.key and pt.player_id = v_me
   order by t.sort;
end $$;

revoke execute on function public.submit_ballot(uuid, jsonb, jsonb),
  public.my_notifications(), public.mark_notification_read(uuid), public.my_trophies(int)
  from public, anon, authenticated;
grant execute on function public.submit_ballot(uuid, jsonb, jsonb),
  public.my_notifications(), public.mark_notification_read(uuid), public.my_trophies(int)
  to authenticated;
