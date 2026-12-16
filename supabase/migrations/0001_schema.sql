-- RajitAPP 0001: esquema base. Anonimato: ratings/award_votes/month_votes NO guardan autor
-- ni fecha; ballots/month_ballots son solo el "recibo" de que alguien voto.

do $$ begin
  execute format('alter database %I set timezone to %L', current_database(), 'Europe/Madrid');
exception when insufficient_privilege then
  raise warning 'no se pudo fijar timezone Europe/Madrid en la BD; configurarlo en el proyecto';
end $$;

create type public.attendance_role as enum ('played', 'injured_bench');
create type public.rating_kind as enum ('player', 'coach');
create type public.award as enum ('mvp', 'dandy', 'vaya_dia');
create type public.badge_kind as enum ('positive', 'negative');
create type public.player_position as enum
  ('POR', 'DFC', 'LD', 'LI', 'MCD', 'MC', 'MCO', 'ED', 'EI', 'MP', 'DEL');

create table public.players (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users on delete set null,
  -- login = username@rajit.invalid (ver lib/supabase/client.ts)
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text not null check (char_length(display_name) between 1 and 40),
  positions public.player_position[] not null default '{}',
  avatar_path text,
  profile_completed boolean not null default false,
  is_admin boolean not null default false,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  -- El jugador nace con la invitacion; posiciones y foto son obligatorias al completar perfil.
  check (not profile_completed or (cardinality(positions) >= 1 and avatar_path is not null)),
  check (array_position(positions, null) is null)
);

create table public.invites (
  code text primary key check (char_length(code) >= 8),
  player_id uuid references public.players on delete cascade,
  expires_at timestamptz not null,
  used_by uuid references auth.users on delete set null,
  used_at timestamptz
);

create table public.matches (
  id uuid primary key default gen_random_uuid(),
  played_on date not null,
  opponent text not null,
  goals_for smallint not null default 0 check (goals_for >= 0),
  goals_against smallint not null default 0 check (goals_against >= 0),
  coach_player_id uuid references public.players,
  published boolean not null default false,
  voting_closes_at timestamptz not null,
  created_by uuid not null references public.players
);

create table public.attendance (
  match_id uuid references public.matches on delete cascade,
  player_id uuid references public.players,
  role public.attendance_role not null,
  primary key (match_id, player_id)
);

create table public.ballots (
  match_id uuid references public.matches on delete cascade,
  voter_id uuid references public.players,
  primary key (match_id, voter_id)
);

create table public.badges (
  key text primary key,
  label text not null,
  emoji text not null,
  kind public.badge_kind not null
);

create table public.ratings (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches on delete cascade,
  target_id uuid not null references public.players,
  kind public.rating_kind not null,
  score numeric(3,1) not null check (score between 1 and 10 and score * 2 = floor(score * 2)),
  comment text check (char_length(comment) <= 280),
  pos_badge text references public.badges,
  neg_badge text references public.badges
);

create function public.ratings_check_badges() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.kind = 'coach' and (new.pos_badge is not null or new.neg_badge is not null) then
    raise exception 'el DT no lleva insignias';
  end if;
  if new.pos_badge is not null and
     (select kind from public.badges where key = new.pos_badge) is distinct from 'positive' then
    raise exception 'pos_badge debe ser positiva';
  end if;
  if new.neg_badge is not null and
     (select kind from public.badges where key = new.neg_badge) is distinct from 'negative' then
    raise exception 'neg_badge debe ser negativa';
  end if;
  return new;
end $$;

create trigger ratings_check_badges before insert or update on public.ratings
for each row execute function public.ratings_check_badges();

create table public.award_votes (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches on delete cascade,
  award public.award not null,
  target_id uuid not null references public.players
);

create table public.month_polls (
  month date primary key check (extract(day from month) = 1),
  closes_at timestamptz not null
);

create table public.month_ballots (
  month date references public.month_polls on delete cascade,
  voter_id uuid references public.players,
  primary key (month, voter_id)
);

create table public.month_votes (
  id uuid primary key default gen_random_uuid(),
  month date not null references public.month_polls on delete cascade,
  target_id uuid not null references public.players
);

create index on public.ratings (match_id);
create index on public.award_votes (match_id);
create index on public.attendance (player_id);
create index on public.matches (played_on);

-- Catalogo de insignias: dato de referencia (tambien en produccion), por eso va en migracion.
insert into public.badges (key, label, emoji, kind) values
  ('mago',        'Mago del balón',        '🪄', 'positive'),
  ('muro',        'Muro infranqueable',    '🧱', 'positive'),
  ('pulmon',      'Pulmón infinito',       '🫁', 'positive'),
  ('killer',      'Killer del área',       '🎯', 'positive'),
  ('salvador',    'Salvador',              '🦸', 'positive'),
  ('masterclass', 'Masterclass táctica',   '🧠', 'positive'),
  ('escopeta',    'Escopeta de feria',     '🔫', 'negative'),
  ('coladero',    'Coladero',              '🕳️', 'negative'),
  ('desaparecido','Desaparecido',          '👻', 'negative'),
  ('pies_madera', 'Pies de madera',        '🪵', 'negative'),
  ('fundido',     'Fundido al min 10',     '🥵', 'negative'),
  ('mantequilla', 'Manos de mantequilla',  '🧈', 'negative');
