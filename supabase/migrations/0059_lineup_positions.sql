-- RajitAPP 0059: posiciones de los titulares en el campo (fútbol 7). Sin relación con votos ni recibos.
create table public.match_lineup_positions (
  match_id uuid not null references public.matches on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  x smallint not null check (x between 0 and 100),
  y smallint not null check (y between 0 and 100),
  primary key (match_id, player_id)
);
alter table public.match_lineup_positions enable row level security;
revoke all on public.match_lineup_positions from public, anon, authenticated;
grant select on public.match_lineup_positions to authenticated;

-- Mismo criterio que attendance_select (0002).
create policy match_lineup_positions_select on public.match_lineup_positions for select to authenticated
  using (public.is_member() and (public.is_admin()
         or exists (select 1 from public.matches m where m.id = match_id and m.published)));

create function public.set_match_lineup(p_match uuid, p_slots jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_match public.matches;
  v_n int;
begin
  if not public.is_admin() then
    raise exception 'Solo el admin puede editar la alineación.';
  end if;
  -- Bloqueo del partido primero (patrón 0056).
  select * into v_match from public.matches where id = p_match for update;
  if not found or not v_match.published then
    raise exception 'Partido no encontrado o sin publicar.';
  end if;
  if v_match.finished then
    raise exception 'El partido ya está terminado.';
  end if;
  if p_slots is null or jsonb_typeof(p_slots) <> 'array' then
    raise exception 'Alineación no válida.';
  end if;
  v_n := jsonb_array_length(p_slots);
  if v_n > 7 then
    raise exception 'La alineación admite como máximo 7 titulares.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where jsonb_typeof(e) <> 'object' or jsonb_typeof(e->'player_id') <> 'string'
                 or jsonb_typeof(e->'x') <> 'number' or jsonb_typeof(e->'y') <> 'number') then
    raise exception 'Alineación no válida.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where (e->>'x')::numeric not between 0 and 100 or (e->>'y')::numeric not between 0 and 100) then
    raise exception 'Posición fuera del campo.';
  end if;
  if (select count(distinct e->>'player_id') from jsonb_array_elements(p_slots) e) <> v_n then
    raise exception 'Jugador repetido en la alineación.';
  end if;
  if exists (select 1 from jsonb_array_elements(p_slots) e
              where not exists (select 1 from public.attendance a
                                 where a.match_id = p_match and a.role = 'played'
                                   and a.player_id::text = e->>'player_id')) then
    raise exception 'Solo pueden ser titulares los jugadores de la alineación.';
  end if;

  delete from public.match_lineup_positions where match_id = p_match;
  insert into public.match_lineup_positions (match_id, player_id, x, y)
  select p_match, (e->>'player_id')::uuid, round((e->>'x')::numeric)::smallint, round((e->>'y')::numeric)::smallint
    from jsonb_array_elements(p_slots) e;

  -- attendance_frozen (0025) permite cambiar starter aun con votos.
  update public.attendance a
     set starter = exists (select 1 from jsonb_array_elements(p_slots) e where e->>'player_id' = a.player_id::text)
   where a.match_id = p_match and a.role = 'played';
end $$;
revoke execute on function public.set_match_lineup(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.set_match_lineup(uuid, jsonb) to authenticated;

-- Quien deja de jugar (cambio de rol o borrado de su fila) pierde su posición en el campo.
create function public.lineup_positions_clean() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' or new.role <> 'played' then
    delete from public.match_lineup_positions where match_id = old.match_id and player_id = old.player_id;
  end if;
  return null;
end $$;
revoke execute on function public.lineup_positions_clean() from public, anon, authenticated;

create trigger lineup_positions_clean after delete or update of role on public.attendance
  for each row execute function public.lineup_positions_clean();
