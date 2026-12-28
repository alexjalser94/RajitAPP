-- RajitAPP 0174: la foto original (con fondo) solo la lee su dueño.
-- Un miembro lee de otro únicamente el fichero que players.avatar_path referencia ahora mismo.
alter policy avatars_read on storage.objects
  using (bucket_id = 'avatars'
         and ((storage.foldername(name))[1] = auth.uid()::text
              or (public.is_member()
                  and exists (select 1 from public.players p where p.avatar_path = objects.name))));

-- Los premios del mes congelados (month_award_results) guardan el avatar_path del día del cierre, que puede ya no estar referenciado
-- (o ser la original): se sirve siempre el actual.
create or replace function public.month_winners() returns table (month date, awards jsonb)
language sql stable security definer set search_path = '' as $$
  select r.month, coalesce((
           select jsonb_agg(a || jsonb_build_object('holders', coalesce((
                    select jsonb_agg(h || jsonb_build_object('avatar_path', p.avatar_path) order by n)
                      from jsonb_array_elements(a->'holders') with ordinality x(h, n)
                      left join public.players p on p.id = (h->>'player_id')::uuid), '[]'::jsonb)))
             from jsonb_array_elements(r.awards) a
            where a->>'key' in ('mejor_puntuacion', 'paquete')), '[]'::jsonb)
    from public.month_award_results r
   where public.is_member()
   order by r.month desc
$$;
