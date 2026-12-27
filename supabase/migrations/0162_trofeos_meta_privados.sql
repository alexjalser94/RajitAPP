-- 0162: las metas delatan la posesión de trofeos privados (cuentan sobre todos): pasan a privadas.
update public.trophies set private = true where key in ('caza_tesoros', 'cristobal_colon', 'el_antiheroe');
