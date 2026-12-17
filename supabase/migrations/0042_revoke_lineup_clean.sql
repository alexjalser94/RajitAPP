-- RajitAPP 0042: endurecimiento. attendance_lineup_clean() (0025) es una función de trigger y nunca
-- debe ser ejecutable por usuarios; se le quita el EXECUTE por defecto de PUBLIC/anon/authenticated.
revoke execute on function public.attendance_lineup_clean() from public, anon, authenticated;
