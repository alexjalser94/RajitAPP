begin;
select plan(1);

select is((select kind::text from public.badges where key = 'fuego_amigo'), 'negative',
  '0047: fuego_amigo existe y es una chapa negativa');

select * from finish();
rollback;
