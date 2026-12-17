-- RajitAPP 0025: titulares y portero en la alineación. Sin relación con votos ni recibos.
alter table public.attendance
  add column starter boolean not null default false,
  add column goalkeeper boolean not null default false,
  add constraint attendance_lineup_needs_played check ((not starter and not goalkeeper) or role = 'played');

-- Mismo cuerpo que 0011; con votos solo se permite cambiar titular/portero (no jugador, partido ni rol).
create or replace function public.attendance_frozen() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_match uuid := coalesce(new.match_id, old.match_id);
begin
  -- Borrado en cascada del partido: no bloquear.
  if not exists (select 1 from public.matches where id = v_match) then
    return coalesce(new, old);
  end if;
  if tg_op = 'UPDATE'
     and (new.match_id, new.player_id, new.role) is not distinct from (old.match_id, old.player_id, old.role) then
    return new;
  end if;
  -- ponytail: check-then-act sin bloqueo; un voto concurrente con una edicion de
  -- alineacion puede colarse. Aceptado (un admin, pocos usuarios); FOR SHARE en matches si importa.
  if exists (select 1 from public.ballots where match_id = v_match)
     or (tg_op = 'UPDATE' and exists (select 1 from public.ballots where match_id = old.match_id)) then
    raise exception 'alineación cerrada: ya hay votos';
  end if;
  return coalesce(new, old);
end $$;
revoke execute on function public.attendance_frozen() from public, anon, authenticated;

-- Si el rol deja de ser 'played' (p. ej. confirm_attendance asigna DT), titular y portero se limpian
-- en vez de violar el check.
create or replace function public.attendance_lineup_clean() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.role <> 'played' then
    new.starter := false;
    new.goalkeeper := false;
  end if;
  return new;
end $$;

create trigger attendance_lineup_clean before insert or update on public.attendance
  for each row execute function public.attendance_lineup_clean();
