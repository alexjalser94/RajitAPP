-- 0094 Cartas de jugador (coleccionable): media, atributos y ediciones DERIVADOS (no se guardan) solo de datos visibles.
-- * Chapas: interna badge_rows() = recuento AGREGADO por (partido, objetivo, chapa), solo partidos con results_visible
--   (votación cerrada) y objetivos con >= anon_threshold() valoraciones (mismo criterio que stat_rows). Nunca autor, id,
--   comment_key ni filas por votante. Resto: form_series (0091, que parte de stat_rows/target_scores), match_reports,
--   attendance, match_signups (faltas), market_ledger y market_moves_sport (0089). Nada en vivo.
-- * Constantes en card_params() (propuesta a calibrar): media = 0,50 nota (99(n+2)/12) + 0,25 atributos + 0,15 balance
--   MVP/Dandy/ÑVP + 0,10 forma (0,99 F, o 60 sin índice); todo parte de 60 y se suaviza con n/(n+5); señales de atributo
--   acotadas a ±25; consolidada desde 5 partidos válidos. Porteros (EST PAR SAQ REF VEL POS) si la mayoría de sus
--   partidos válidos fue con attendance.goalkeeper. Atributo sin ninguna señal = 60 «estimado».
-- * Ediciones derivadas de la serie: una corrección las rectifica sola; una por (tipo, partido). No tocan el mercado.
-- * Internas sin grant: card_params, card_rarity, badge_rows, card_series, card_editions.
--   RPC a miembros: player_card, card_album (solo jugadores con cuenta, activos y no pendientes).

create function public.card_params() returns jsonb
language sql immutable set search_path = '' as $$
  select '{"version":1,"start":60,"w_note":0.50,"w_attr":0.25,"w_bal":0.15,"w_form":0.10,"smooth":5,"cap":25,
    "consolidated":5,"badge_scale":100,"event_scale":15,"bal_scale":100,"bal_dandy":0.5,"heroe_min":6,
    "refs":{"goals":0.5,"assists":0.5,"clean":0.3},
    "rarity":[[95,"galactico"],[85,"oro_elite"],[75,"oro"],[60,"plata"],[50,"bronce"],[40,"madera"],[0,"carton"]],
    "field":{"RIT":{"pos":["pulmon"],"neg":["fundido","tortuga"]},
             "TIR":{"pos":["killer"],"neg":["escopeta","francotirador_palomas"],"ev":"goals"},
             "PAS":{"pos":["equipo","guante_pie","arquitecto"],"neg":["inofensivo","asistencia_rival"],"ev":"assists"},
             "REG":{"pos":["mago"],"neg":["dos_zurdos","control_hormigon"]},
             "DEF":{"pos":["muro","salvador","pulpo"],"neg":["coladero","alergico_defender"]},
             "FIS":{"pos":["pulmon","bombero"],"neg":["fundido"]}},
    "gk":{"EST":{"pos":["salvador","pulpo"],"neg":[]},
          "PAR":{"pos":["manos_hierro"],"neg":["mantequilla"]},
          "SAQ":{"pos":["guante_pie"],"neg":[],"ev":"assists"},
          "REF":{"pos":["pulpo","manos_hierro"],"neg":["mantequilla"]},
          "VEL":{"pos":["pulmon"],"neg":["fundido"]},
          "POS":{"pos":["muro"],"neg":["coladero"],"ev":"clean"}},
    "ed":{"on_fire":90,"frozen":15,"modo_dios":9,"cono_oro":5,"sinverguenza":10,"wallapop":25,"black_friday":-10},
    "editions":["mvp","nvp","dandy","modo_dios","cono_oro","on_fire","frozen","sinverguenza","wallapop",
                "black_friday","winter","redencion","heroe"]}'::jsonb
$$;
revoke execute on function public.card_params() from public, anon, authenticated;

create function public.card_rarity(p numeric) returns text
language sql immutable set search_path = '' as $$
  select r->>1 from jsonb_array_elements(public.card_params()->'rarity') r
   where coalesce(p, 60) >= (r->>0)::numeric order by (r->>0)::numeric desc limit 1
$$;
revoke execute on function public.card_rarity(numeric) from public, anon, authenticated;

-- Chapas recibidas por objetivo y partido: solo agregado, votación cerrada y >= k valoraciones del objetivo.
create function public.badge_rows()
returns table (match_id uuid, target_id uuid, badge_key text, n int)
language sql stable security definer set search_path = '' as $$
  with vm as (select m.id from public.matches m where public.results_visible(m.id)),
  ok as (
    select r.match_id, r.target_id from public.ratings r join vm on vm.id = r.match_id
     where r.kind = 'player' group by 1, 2 having count(*) >= public.anon_threshold()
  )
  select r.match_id, r.target_id, k, count(*)::int
    from public.ratings r join ok on ok.match_id = r.match_id and ok.target_id = r.target_id
    cross join lateral unnest(r.badges) k
   where r.kind = 'player'
   group by 1, 2, 3
$$;
revoke execute on function public.badge_rows() from public, anon, authenticated;

-- Carta tras cada partido válido (fila de form_series) de los jugadores con cuenta, activos y no pendientes.
create function public.card_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, overall numeric,
               attrs jsonb, estimated text[], gk boolean, f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.card_params() p),
  fs as materialized (
    select s.* from public.form_series() s
      join public.players pl on pl.id = s.player_id and pl.active and not pl.pending and pl.user_id is not null
  ), kind as (
    select fs.player_id, count(*) filter (where a.goalkeeper) * 2 > count(*) gk
      from fs join public.attendance a on a.match_id = fs.match_id and a.player_id = fs.player_id
     group by 1
  ), amap as (
    select t.k ctype, e.key attr, e.value->>'ev' ev, b.badge, b.sgn
      from prm cross join (values ('field'), ('gk')) t(k)
      cross join lateral jsonb_each(prm.p->t.k) e
      cross join lateral (select x badge, 1 sgn from jsonb_array_elements_text(e.value->'pos') x
                          union all select x, -1 from jsonb_array_elements_text(e.value->'neg') x) b
  ), ats as (select distinct ctype, attr, ev from amap),
  br as materialized (select * from public.badge_rows()),
  per as (
    select fs.player_id, fs.ord, fs.n, at.attr, at.ev, coalesce(s.sig, 0) sig, coalesce(s.cnt, 0) cnt,
           case at.ev when 'goals' then coalesce(rp.goals, 0) when 'assists' then coalesce(rp.assists, 0)
                      when 'clean' then (a.goalkeeper and m.goals_against = 0)::int else 0 end ev_n
      from fs join kind on kind.player_id = fs.player_id
      join ats at on at.ctype = case when kind.gk then 'gk' else 'field' end
      join public.matches m on m.id = fs.match_id
      join public.attendance a on a.match_id = fs.match_id and a.player_id = fs.player_id
      left join public.match_reports rp on rp.match_id = fs.match_id and rp.player_id = fs.player_id
      left join lateral (
        select sum(am.sgn * br.n) sig, sum(br.n) cnt from amap am join br on br.badge_key = am.badge
         where am.ctype = at.ctype and am.attr = at.attr and br.match_id = fs.match_id and br.target_id = fs.player_id) s on true
  ), cum as (
    select per.player_id, per.ord, per.attr, per.ev,
           sum(per.sig) over w csig, sum(per.cnt) over w ccnt, sum(per.n) over w cn, sum(per.ev_n) over w cev
      from per window w as (partition by per.player_id, per.attr order by per.ord)
  ), av as (
    select c.player_id, c.ord, c.attr, c.ccnt = 0 and c.cev = 0 est,
           least((prm.p->>'cap')::numeric, greatest(-(prm.p->>'cap')::numeric,
             (prm.p->>'badge_scale')::numeric * c.csig / greatest(c.cn, 1)
             + case when c.ev is null then 0 else (prm.p->>'event_scale')::numeric
                    * least(1, c.cev::numeric / c.ord / (prm.p->'refs'->>c.ev)::numeric) end)) contrib
      from cum c cross join prm
  ), ag as (
    select av.player_id, av.ord,
           jsonb_object_agg(av.attr, round(least(99, greatest(0, (prm.p->>'start')::numeric
             + av.ord::numeric / (av.ord + (prm.p->>'smooth')::numeric) * av.contrib)), 1)) attrs,
           coalesce(array_agg(av.attr order by av.attr) filter (where av.est), '{}') est,
           (prm.p->>'start')::numeric + avg(av.contrib) attr_raw
      from av cross join prm group by av.player_id, av.ord, prm.p
  ), cn as (
    select fs.*, avg(fs.score) over w avg_s, count(*) filter (where fs.mvp) over w cm,
           count(*) filter (where fs.dandy) over w cd, count(*) filter (where fs.vaya) over w cv
      from fs window w as (partition by fs.player_id order by fs.ord)
  )
  select cn.player_id, cn.match_id, cn.played_on, cn.jornada, cn.ord,
         least(99, greatest(0, st + cn.ord::numeric / (cn.ord + (prm.p->>'smooth')::numeric) * (
           (prm.p->>'w_note')::numeric * least(99, greatest(0, 99 * (cn.avg_s + 2) / 12))
           + (prm.p->>'w_attr')::numeric * ag.attr_raw
           + (prm.p->>'w_bal')::numeric * least(99, greatest(0, st + (prm.p->>'bal_scale')::numeric
                 * (cn.cm + (prm.p->>'bal_dandy')::numeric * cn.cd - cn.cv) / cn.ord))
           + (prm.p->>'w_form')::numeric * coalesce(0.99 * cn.f, st) - st))),
         ag.attrs, ag.est, kind.gk, cn.f, cn.score, cn.mvp, cn.dandy, cn.vaya
    from cn cross join prm cross join lateral (select (prm.p->>'start')::numeric st) s0
    join ag on ag.player_id = cn.player_id and ag.ord = cn.ord
    join kind on kind.player_id = cn.player_id
$$;
revoke execute on function public.card_series() from public, anon, authenticated;

-- Ediciones especiales: una fila por (jugador, tipo, partido). Solo las derivables hoy y fiables.
-- card_editions_from recibe la serie ya calculada (jsonb de card_series) para no recalcularla.
create function public.card_editions_from(p_series jsonb)
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.card_params() p),
  ok as materialized (select id from public.players where active and not pending and user_id is not null),
  sx as materialized (
    select cs.*, lag(cs.f) over w pf, lag(cs.vaya) over w pv, lag(cs.overall) over w po,
           count(*) filter (where cs.vaya) over w cv
      from jsonb_to_recordset(p_series) cs(player_id uuid, match_id uuid, played_on date, ord int, overall numeric,
                                           f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
     window w as (partition by cs.player_id order by cs.ord)
  ), pre as (
    select sx.player_id, sx.match_id, sx.mvp,
           rank() over (partition by sx.match_id order by coalesce(sx.po, (prm.p->>'start')::numeric)) rk,
           count(*) over (partition by sx.match_id) cnt
      from sx cross join prm
  ), fm as (select m.id, m.played_on, m.jornada from public.matches m where m.published and m.finished and not m.cancelled
  ), ab as (
    select ms.player_id, ms.match_id,
           row_number() over (partition by ms.player_id order by fm.played_on, fm.jornada nulls last, fm.id) k
      from public.match_signups ms join fm on fm.id = ms.match_id where ms.status = 'absent'
  ), ml as (
    select l.player_id, l.match_id, l.value_after,
           lag(l.value_after) over (partition by l.player_id order by l.played_on, l.jornada nulls last, l.match_id) pv
      from public.market_ledger(null) l
  ), ev as (
    select sx.player_id, 'mvp' e, sx.match_id from sx where sx.mvp
    union all select sx.player_id, 'nvp', sx.match_id from sx where sx.vaya
    union all select sx.player_id, 'dandy', sx.match_id from sx where sx.dandy
    union all select sx.player_id, 'modo_dios', sx.match_id from sx, prm where sx.score >= (prm.p->'ed'->>'modo_dios')::numeric
    union all select sx.player_id, 'cono_oro', sx.match_id from sx, prm where sx.vaya and sx.cv = (prm.p->'ed'->>'cono_oro')::int
    union all select sx.player_id, 'on_fire', sx.match_id from sx, prm
               where sx.f >= (prm.p->'ed'->>'on_fire')::numeric and coalesce(sx.pf < (prm.p->'ed'->>'on_fire')::numeric, true)
    union all select sx.player_id, 'frozen', sx.match_id from sx, prm
               where sx.f < (prm.p->'ed'->>'frozen')::numeric and coalesce(sx.pf >= (prm.p->'ed'->>'frozen')::numeric, true)
    union all select sx.player_id, 'winter', sx.match_id from sx where sx.mvp and extract(month from sx.played_on) = 12
    union all select sx.player_id, 'redencion', sx.match_id from sx where sx.mvp and sx.pv
    union all select pre.player_id, 'heroe', pre.match_id from pre, prm
               where pre.mvp and pre.rk <= 3 and pre.cnt >= (prm.p->>'heroe_min')::int
    union all select ab.player_id, 'sinverguenza', ab.match_id from ab, prm where ab.k = (prm.p->'ed'->>'sinverguenza')::int
    union all select ml.player_id, 'wallapop', ml.match_id from ml, prm
               where ml.value_after < (prm.p->'ed'->>'wallapop')::numeric and coalesce(ml.pv, 100) >= (prm.p->'ed'->>'wallapop')::numeric
    union all select mm.player_id, 'black_friday', mm.match_id from public.market_moves_sport(null) mm, prm
               where mm.delta <= (prm.p->'ed'->>'black_friday')::numeric
  )
  select distinct ev.player_id, ev.e, ev.match_id, fm.played_on, fm.jornada
    from ev join ok on ok.id = ev.player_id join fm on fm.id = ev.match_id
$$;
revoke execute on function public.card_editions_from(jsonb) from public, anon, authenticated;

create function public.card_series_json() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb) from public.card_series() s
$$;
revoke execute on function public.card_series_json() from public, anon, authenticated;

create function public.card_editions()
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable security definer set search_path = '' as $$
  select * from public.card_editions_from(public.card_series_json())
$$;
revoke execute on function public.card_editions() from public, anon, authenticated;

-- Carta actual: media, rareza, atributos, provisional, forma, máx/mín y evolución por jornada. null si no tiene carta.
create function public.player_card(p_player uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_p uuid := coalesce(p_player, public.me());
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.players where id = v_p and active and not pending and user_id is not null) then
    return null;
  end if;
  with prm as (select public.card_params() p),
  cs as materialized (select * from public.card_series() s where s.player_id = v_p),
  cur as (select * from cs order by ord desc limit 1)
  select jsonb_build_object(
    'player_id', v_p,
    'overall', round(coalesce(cur.overall, (prm.p->>'start')::numeric)),
    'rarity', public.card_rarity(coalesce(cur.overall, (prm.p->>'start')::numeric)),
    'gk', coalesce(cur.gk, false),
    'attrs', cur.attrs,
    'estimated', coalesce(to_jsonb(cur.estimated), '[]'),
    'n', coalesce(cur.ord, 0),
    'provisional', coalesce(cur.ord, 0) < (prm.p->>'consolidated')::int,
    'form', round(cur.f),
    'max', (select round(max(overall)) from cs),
    'min', (select round(min(overall)) from cs),
    'history', coalesce((select jsonb_agg(jsonb_build_object('match_id', match_id, 'jornada', jornada,
                 'played_on', played_on, 'overall', round(overall, 1)) order by ord) from cs), '[]'))
    into v
    from prm left join cur on true;
  return v;
end $$;
revoke execute on function public.player_card(uuid) from public, anon;
grant execute on function public.player_card(uuid) to authenticated;

-- Álbum: ediciones desbloqueadas con la carta del momento (media/atributos de la serie) y tipos pendientes (siluetas).
create function public.card_album(p_player uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_p uuid := coalesce(p_player, public.me());
  v jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.players where id = v_p and active and not pending and user_id is not null) then
    return null;
  end if;
  with prm as (select public.card_params() p),
  sj as materialized (select public.card_series_json() j),
  cs as materialized (
    select s.* from sj, jsonb_to_recordset(sj.j) s(player_id uuid, match_id uuid, played_on date, jornada smallint, ord int,
         overall numeric, attrs jsonb, estimated text[], gk boolean, f numeric, score numeric, mvp boolean, dandy boolean,
         vaya boolean)
     where s.player_id = v_p),
  ed as materialized (select e.* from sj, public.card_editions_from(sj.j) e where e.player_id = v_p),
  er as (
    select ed.*, snap.overall, snap.attrs, coalesce(snap.gk, false) gk,
           case when extract(month from ed.played_on) >= 8
                then extract(year from ed.played_on)::int || '/' || lpad(((extract(year from ed.played_on)::int + 1) % 100)::text, 2, '0')
                else (extract(year from ed.played_on)::int - 1) || '/' || lpad((extract(year from ed.played_on)::int % 100)::text, 2, '0') end season
      from ed left join lateral (
        select cs.overall, cs.attrs, cs.gk from cs where cs.played_on <= ed.played_on order by cs.played_on desc, cs.ord desc limit 1) snap on true
  )
  select jsonb_build_object(
    'editions', coalesce((select jsonb_agg(jsonb_build_object(
        'edition', r.edition, 'match_id', r.match_id, 'jornada', r.jornada, 'played_on', r.played_on, 'season', r.season,
        'overall', round(coalesce(r.overall, (prm.p->>'start')::numeric)),
        'rarity', public.card_rarity(coalesce(r.overall, (prm.p->>'start')::numeric)),
        'gk', r.gk, 'attrs', r.attrs) order by r.played_on desc, r.edition) from er r), '[]'),
    'pending', coalesce((select jsonb_agg(k) from jsonb_array_elements_text(prm.p->'editions') k
                          where k not in (select edition from ed)), '[]'))
    into v from prm;
  return v;
end $$;
revoke execute on function public.card_album(uuid) from public, anon;
grant execute on function public.card_album(uuid) to authenticated;
