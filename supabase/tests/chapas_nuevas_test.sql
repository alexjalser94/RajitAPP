-- 0080: chapas nuevas en el catálogo (10 negativas, 4 positivas) y sin claves repetidas.
begin;
select plan(2);

select is((select count(*)::int from public.badges
            where key in ('cono_botas','asistencia_rival','gps_averiado','chupon','alergico_defender',
                          'control_hormigon','francotirador_palomas','fichaje_fraudulento',
                          'modo_espectador','enemigo_contragolpe') and kind = 'negative'),
          10, '0080: 10 chapas negativas nuevas');
select is((select count(*)::int from public.badges
            where key in ('arquitecto','guante_pie','dueno_banda','bombero') and kind = 'positive'),
          4, '0080: 4 chapas positivas nuevas');

select * from finish();
rollback;
