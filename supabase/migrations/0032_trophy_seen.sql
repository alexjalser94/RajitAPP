-- Aviso de trofeo nuevo ("sobre"): player_trophies.seen. Los trofeos ya ganados no avisan (backfill).
-- my_trophies no cambia: inserta con el default (false) y, si un revocable o meta se pierde y se
-- recupera, la fila se borra y se reinserta, por lo que vuelve a avisar.
alter table public.player_trophies add column seen boolean not null default true;
alter table public.player_trophies alter column seen set default false;

-- Trofeos ganados y aún sin ver del jugador autenticado.
create or replace function public.unseen_trophies()
returns table (key text, label text, emoji text)
language sql stable security definer set search_path = '' as $$
  select t.key, t.label, t.emoji
    from public.player_trophies pt
    join public.trophies t on t.key = pt.trophy_key
   where pt.player_id = public.me() and not pt.seen and public.is_member()
   order by pt.unlocked_at, t.sort;
$$;

create or replace function public.mark_trophies_seen(p_keys text[])
returns void
language sql volatile security definer set search_path = '' as $$
  update public.player_trophies pt set seen = true
   where pt.player_id = public.me() and pt.trophy_key = any (p_keys) and not pt.seen;
$$;

revoke execute on function public.unseen_trophies(), public.mark_trophies_seen(text[]) from public, anon, authenticated;
grant execute on function public.unseen_trophies(), public.mark_trophies_seen(text[]) to authenticated;
