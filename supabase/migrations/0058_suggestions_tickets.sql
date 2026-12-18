-- Buzón de sugerencias como tickets permanentes: borrar al jugador (o el borrado de lanzamiento)
-- ya no se lleva sus sugerencias. Solo se borran a mano desde la base de datos; la app no puede.
alter table public.suggestions alter column player_id drop not null;
alter table public.suggestions drop constraint suggestions_player_id_fkey;
alter table public.suggestions add constraint suggestions_player_id_fkey
  foreign key (player_id) references public.players on delete set null;

-- Nombre del autor al crear, para verlo aunque el jugador ya no exista.
alter table public.suggestions add column author_name text;
update public.suggestions s set author_name = p.display_name
  from public.players p where p.id = s.player_id;

-- Número de ticket visible (#N), con las existentes numeradas por fecha.
alter table public.suggestions add column ticket_no bigint;
update public.suggestions s set ticket_no = r.n
  from (select id, row_number() over (order by created_at, id) n from public.suggestions) r
 where r.id = s.id;
alter table public.suggestions alter column ticket_no set not null;
alter table public.suggestions alter column ticket_no add generated always as identity;
select setval(pg_get_serial_sequence('public.suggestions', 'ticket_no'),
              coalesce((select max(ticket_no) from public.suggestions), 0) + 1, false);
alter table public.suggestions add constraint suggestions_ticket_no_key unique (ticket_no);

create or replace function public.submit_suggestion(p_body text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member() then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  if p_body is null or char_length(btrim(p_body)) not between 1 and 1000 then
    raise exception 'Escribe entre 1 y 1000 caracteres.';
  end if;
  -- Freno sencillo contra abuso: 5 al día por jugador.
  if (select count(*) from public.suggestions
       where player_id = v_me and created_at > now() - interval '1 day') >= 5 then
    raise exception 'Has enviado demasiadas sugerencias hoy. Inténtalo mañana.';
  end if;
  insert into public.suggestions (player_id, author_name, body)
  values (v_me, (select display_name from public.players where id = v_me), btrim(p_body));
end $$;
