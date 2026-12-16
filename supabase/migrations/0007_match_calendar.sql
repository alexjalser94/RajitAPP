-- RajitAPP 0007: datos de calendario de la liga en matches (jornada, hora, local/visitante, campo, finalizado).
-- jornada unica: permite actualizar el calendario cada semana con upsert sin duplicar (un solo equipo).
-- finished distingue 'no jugado' de un 0-0 real (goals_* siguen not null default 0).
alter table public.matches
  add column jornada  smallint check (jornada > 0),
  add column kickoff  time,
  add column is_home  boolean not null default true,
  add column venue    text,
  add column finished boolean not null default false,
  add constraint matches_jornada_key unique (jornada);
