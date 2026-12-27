-- 0173 (v1.1.0): catálogo de honoríficos para el formulario del admin.
-- public.trophies sigue sin lectura directa (0008): abrirla filtraría los trofeos secretos.
create function public.honorary_catalog()
returns table (key text, label text, emoji text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.is_admin() is not true then raise exception 'sin permiso' using errcode = '42501'; end if;
  return query select t.key, t.label, t.emoji from public.trophies t where t.honorary order by t.sort;
end $$;

revoke execute on function public.honorary_catalog() from public, anon, authenticated;
grant execute on function public.honorary_catalog() to authenticated;
