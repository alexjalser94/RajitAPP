-- 0112 Cartas v2 (spec 04, fase 1). Base, evolución, instantáneas y ediciones siguen DERIVADAS (no se guardan); solo se
-- guarda la campaña inicial (votos temporales sin autor), su resultado agregado (card_initial), el log de posición
-- favorita (card_positions) y la carta visible (card_display). Sin campaña 'initial' publicada, todo es v1 (card_series_v1).
-- ANONIMATO (patrón Gala 0101, SIN excepción nueva de autor):
-- * card_vote_receipts = SOLO recibo (campaña, votante, objetivo); card_votes = SOLO voto (uuid v4, campaña, objetivo,
--   atributos), sin votante, fecha, secuencia ni vínculo con el recibo. Recibo primero (la PK impide el doble voto).
--   Voto DEFINITIVO; el borrador vive solo en el dispositivo. Al publicar (una sola vez) o cancelar se BORRAN votos y recibos.
-- * Ninguna RPC devuelve nº de votos, recibos, participación ni medias parciales, tampoco al admin. Por atributo:
--   n < anon_threshold() = sin datos (null), n < min_votes = provisional, si no ok. Tras cerrar, el admin solo ve qué
--   (objetivo, atributo) quedan por debajo del mínimo (consecuencia aceptada, como «desierto» en Gala).
-- * card_badge_balance() (interna, sin grant, aprobada por el dueño): lee ratings fila a fila con los MISMOS filtros que
--   badge_rows (votación cerrada, >= anon_threshold() valoraciones del objetivo) y devuelve solo (partido, objetivo,
--   familia, atributo, p, q, n); nunca autor, id ni comment_key. Matiz aceptado: deja ver si dos chapas del mismo
--   atributo salieron de la misma papeleta. Ninguna RPC devuelve p/q/n, solo el delta escalonado.
-- Decisiones del dueño (menores): Originals congeladas tal como en v1 (se siguen derivando igual, family 'originals',
-- sin la exigencia de carta consolidada); RIT, EST, REF y POS tienen chapas de un solo signo y derivan en un solo sentido
-- hasta activar chapas nuevas (no se activan aquí); POTM sigue siendo mejor_puntuacion (0103); el cambio de familia de
-- posición no se bloquea (marca recalibration_needed).
-- Un partido cuyo results_visible llega tarde reordena la serie y rectifica las instantáneas posteriores (derivado).
-- Redefine (mismas firmas y grants): card_params, card_series, card_editions_from, player_card, card_album.

create table public.card_campaigns (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('initial', 'recalibration')),
  status text not null default 'draft' check (status in ('draft', 'open', 'closed', 'published', 'cancelled')),
  min_votes smallint not null default 5 check (min_votes between 3 and 15), -- se fija al crear; no hay RPC para editarlo
  closes_at timestamptz,
  opened_at timestamptz,
  published_at timestamptz,
  complementary boolean not null default false,
  created_by uuid references public.players on delete set null,
  created_at timestamptz not null default now()
);
create unique index card_campaigns_one_live on public.card_campaigns ((true)) where status in ('draft', 'open', 'closed');
alter table public.card_campaigns enable row level security;
revoke all on public.card_campaigns from public, anon, authenticated;

create table public.card_campaign_targets (
  campaign_id uuid not null references public.card_campaigns on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  family text not null check (family in ('field', 'gk')),
  position text not null check (position in ('DEF', 'MED', 'DEL', 'POR')),
  reopened boolean not null default false,
  primary key (campaign_id, player_id)
);
alter table public.card_campaign_targets enable row level security;
revoke all on public.card_campaign_targets from public, anon, authenticated;

-- SOLO recibo.
create table public.card_vote_receipts (
  campaign_id uuid not null references public.card_campaigns on delete cascade,
  voter_id uuid not null references public.players on delete cascade,
  target_id uuid not null,
  primary key (campaign_id, voter_id, target_id)
);
alter table public.card_vote_receipts enable row level security;
revoke all on public.card_vote_receipts from public, anon, authenticated;

-- SOLO voto: sin votante, fecha, secuencia ni FK al recibo.
create table public.card_votes (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.card_campaigns on delete cascade,
  target_id uuid not null references public.players on delete cascade,
  attrs jsonb not null
);
alter table public.card_votes enable row level security;
revoke all on public.card_votes from public, anon, authenticated;

create table public.card_initial (
  campaign_id uuid not null references public.card_campaigns on delete cascade,
  player_id uuid not null references public.players on delete cascade,
  family text not null check (family in ('field', 'gk')),
  position text not null check (position in ('DEF', 'MED', 'DEL', 'POR')),
  attrs jsonb not null,  -- numeric completo | null
  status jsonb not null, -- ok | provisional | none
  primary key (campaign_id, player_id)
);
alter table public.card_initial enable row level security;
revoke all on public.card_initial from public, anon, authenticated;

create table public.card_positions (
  player_id uuid not null references public.players on delete cascade,
  pos text not null check (pos in ('DEF', 'MED', 'DEL', 'POR')),
  since timestamptz not null,
  primary key (player_id, since)
);
alter table public.card_positions enable row level security;
revoke all on public.card_positions from public, anon, authenticated;

create table public.card_display (
  player_id uuid primary key references public.players on delete cascade,
  edition text not null,
  match_id uuid not null references public.matches on delete cascade,
  updated_at timestamptz not null default now()
);
alter table public.card_display enable row level security;
revoke all on public.card_display from public, anon, authenticated;

-- ===== Internas (sin grant) =====

-- = GROUP de lib/positions.ts.
create function public.card_pos(p text) returns text
language sql immutable set search_path = '' as $$
  select case when p = 'POR' then 'POR' when p in ('DFC', 'LD', 'LI') then 'DEF'
              when p in ('MC', 'MCD', 'MCO', 'MP', 'ED', 'EI') then 'MED' when p = 'DEL' then 'DEL' end
$$;
revoke execute on function public.card_pos(text) from public, anon, authenticated;

insert into public.card_positions (player_id, pos, since)
select id, public.card_pos(positions[1]::text), '-infinity' from public.players where cardinality(positions) >= 1;

create function public.card_positions_log() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v text := public.card_pos(new.positions[1]::text);
begin
  if v is not null and v is distinct from (select c.pos from public.card_positions c where c.player_id = new.id
                                            order by c.since desc limit 1) then
    insert into public.card_positions (player_id, pos, since) values (new.id, v, now())
    on conflict (player_id, since) do update set pos = excluded.pos;
  end if;
  return null;
end $$;
revoke execute on function public.card_positions_log() from public, anon, authenticated;
create trigger players_card_position after insert or update of positions on public.players
  for each row execute function public.card_positions_log();

-- Fecha de activación de v2 (null = v1).
create function public.card_activation() returns timestamptz
language sql stable security definer set search_path = '' as $$
  select min(published_at) from public.card_campaigns where kind = 'initial' and status = 'published'
$$;
revoke execute on function public.card_activation() from public, anon, authenticated;

-- Media winsorizada alrededor de la mediana (n par: media de los centrales). Sin redondeo.
create function public.card_winsor(p_votes numeric[], p_band numeric) returns numeric
language sql immutable set search_path = '' as $$
  with md as (
    select avg(y) m from (select y, row_number() over (order by y) rn, count(*) over () c from unnest(p_votes) y) s
     where rn in ((c + 1) / 2, (c + 2) / 2))
  select avg(least(least(99, md.m + p_band), greatest(greatest(0, md.m - p_band), v))) from md, unnest(p_votes) v
$$;
revoke execute on function public.card_winsor(numeric[], numeric) from public, anon, authenticated;

-- Escalón: nº de umbrales <= v (baremo de chapas y de D).
create function public.card_step(p_v numeric, p_steps jsonb) returns int
language sql immutable set search_path = '' as $$
  select count(*)::int from jsonb_array_elements_text(p_steps) s where p_v >= s::numeric
$$;
revoke execute on function public.card_step(numeric, jsonb) from public, anon, authenticated;

-- Multiplicador por tramo [[umbral, subida, bajada], ...] según el signo.
create function public.card_mult(p_v numeric, p_tab jsonb, p_sign int) returns numeric
language sql immutable set search_path = '' as $$
  select coalesce((select (t->>(case when p_sign > 0 then 1 else 2 end))::numeric from jsonb_array_elements(p_tab) t
                    where p_v >= (t->>0)::numeric order by (t->>0)::numeric desc limit 1), 1)
$$;
revoke execute on function public.card_mult(numeric, jsonb, int) from public, anon, authenticated;

-- A = Σ atributo·peso de la posición (renormalizado si falta algún atributo: solo la carta provisional).
create function public.card_weighted(p_attrs jsonb, p_pos text) returns numeric
language sql stable set search_path = '' as $$
  select sum((p_attrs->>w.key)::numeric * w.value::text::numeric) / nullif(sum(w.value::text::numeric), 0)
    from jsonb_each(public.card_params()->'v2'->'weights'->p_pos) w
   where jsonb_typeof(p_attrs->w.key) = 'number'
$$;
revoke execute on function public.card_weighted(jsonb, text) from public, anon, authenticated;

create or replace function public.card_params() returns jsonb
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
                "black_friday","winter","redencion","heroe",
                "potm","wotm","tots","wots","leyenda","futuras","balon_oro","agente_007"],
    "v2":{"comment":"propuesta a calibrar (§15); cambiarla = versión nueva",
      "attrs":{"field":["RIT","TIR","PAS","REG","DEF","FIS"],"gk":["EST","PAR","SAQ","REF","VEL","POS"]},
      "weights":{"DEF":{"RIT":0.15,"TIR":0.05,"PAS":0.15,"REG":0.05,"DEF":0.40,"FIS":0.20},
                 "MED":{"RIT":0.15,"TIR":0.10,"PAS":0.30,"REG":0.25,"DEF":0.10,"FIS":0.10},
                 "DEL":{"RIT":0.20,"TIR":0.35,"PAS":0.10,"REG":0.20,"DEF":0.05,"FIS":0.10},
                 "POR":{"EST":0.25,"PAR":0.30,"SAQ":0.10,"REF":0.20,"VEL":0.05,"POS":0.10}},
      "mix":[0.60,0.40],"band":15,"min_votes":5,"badge_steps":[0.25,0.5,0.75],
      "note_mult":[[9,1.5,0.5],[8,1.25,0.65],[6,1,0.85],[5,1,1],[3,0.85,1.15],[0,0.65,1.25],[-2,0.5,1.5]],
      "level_mult":[[95,0.25,1.75],[85,0.5,1.5],[75,0.75,1.25],[60,1,1],[40,1.25,0.5],[0,1.5,0.25]],
      "ev_cap":2,"delta_cap":3,"d_steps":[0.5,1,2,3],"h_default":6,"h_window":10,"h_provisional":3,
      "map":{"field":{"RIT":{"pos":[],"neg":["tortuga"]},
                      "TIR":{"pos":["killer"],"neg":["escopeta","francotirador_palomas"]},
                      "PAS":{"pos":["equipo","guante_pie","arquitecto"],"neg":["inofensivo","asistencia_rival"]},
                      "REG":{"pos":["mago"],"neg":["dos_zurdos","control_hormigon"]},
                      "DEF":{"pos":["muro","salvador"],"neg":["coladero","alergico_defender"]},
                      "FIS":{"pos":["pulmon"],"neg":["fundido"]}},
             "gk":{"EST":{"pos":["pulpo"],"neg":[]},
                   "PAR":{"pos":["manos_hierro"],"neg":["mantequilla"]},
                   "REF":{"pos":["salvador"],"neg":[]},
                   "POS":{"pos":[],"neg":["coladero"]}}},
      "fifa":["mvp","potm","tots","futuras","winter","moments","leyenda"]}}'::jsonb
$$;
revoke execute on function public.card_params() from public, anon, authenticated;

-- Resultado de la campaña por objetivo y atributo. Nunca devuelve n.
create function public.card_campaign_compute(p_campaign uuid)
returns table (player_id uuid, family text, pos text, attrs jsonb, status jsonb)
language sql stable security definer set search_path = '' as $$
  with c as (select cc.min_votes from public.card_campaigns cc where cc.id = p_campaign),
  x as (
    select t.player_id, t.family, t.position, k.attr,
           (select array_agg((v.attrs->>k.attr)::numeric) from public.card_votes v
             where v.campaign_id = p_campaign and v.target_id = t.player_id and jsonb_typeof(v.attrs->k.attr) = 'number') vs
      from public.card_campaign_targets t
      cross join lateral jsonb_array_elements_text(public.card_params()->'v2'->'attrs'->t.family) k(attr)
     where t.campaign_id = p_campaign
  ), s as (
    select x.*, case when coalesce(cardinality(x.vs), 0) >= c.min_votes then 'ok'
                     when coalesce(cardinality(x.vs), 0) >= public.anon_threshold() then 'provisional' else 'none' end st
      from x cross join c
  )
  select s.player_id, s.family, s.position,
         jsonb_object_agg(s.attr, case when s.st <> 'none'
                                       then public.card_winsor(s.vs, (public.card_params()->'v2'->>'band')::numeric) end),
         jsonb_object_agg(s.attr, s.st)
    from s group by s.player_id, s.family, s.position
$$;
revoke execute on function public.card_campaign_compute(uuid) from public, anon, authenticated;

-- P/Q por papeleta (ver cabecera): varias chapas del mismo signo cuentan 1; signos opuestos en una papeleta se compensan.
-- Mismos filtros que badge_rows. r.id solo agrupa; jamás se devuelve.
create function public.card_badge_balance()
returns table (match_id uuid, target_id uuid, family text, attr text, p int, q int, n int)
language sql stable security definer set search_path = '' as $$
  with vm as (select m.id from public.matches m where public.results_visible(m.id)),
  ok as (
    select r.match_id, r.target_id, count(*)::int n from public.ratings r join vm on vm.id = r.match_id
     where r.kind = 'player' group by 1, 2 having count(*) >= public.anon_threshold()
  ), amap as (
    select f.key fam, a.key att, b.badge, b.sgn
      from jsonb_each(public.card_params()->'v2'->'map') f
      cross join lateral jsonb_each(f.value) a
      cross join lateral (select x badge, 1 sgn from jsonb_array_elements_text(a.value->'pos') x
                          union all select x, -1 from jsonb_array_elements_text(a.value->'neg') x) b
  ), per as (
    select r.match_id, r.target_id, am.fam, am.att, bool_or(am.sgn = 1) pos, bool_or(am.sgn = -1) neg
      from public.ratings r join ok on ok.match_id = r.match_id and ok.target_id = r.target_id
      cross join lateral unnest(r.badges) k join amap am on am.badge = k
     where r.kind = 'player'
     group by r.id, r.match_id, r.target_id, am.fam, am.att
  )
  select ok.match_id, ok.target_id, per.fam, per.att,
         count(*) filter (where per.pos and not per.neg)::int, count(*) filter (where per.neg and not per.pos)::int, ok.n
    from per join ok on ok.match_id = per.match_id and ok.target_id = per.target_id
   group by ok.match_id, ok.target_id, per.fam, per.att, ok.n
$$;
revoke execute on function public.card_badge_balance() from public, anon, authenticated;

-- Respaldo v1: copia literal del cuerpo de card_series de 0094.
create function public.card_series_v1()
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
revoke execute on function public.card_series_v1() from public, anon, authenticated;

-- Pliegue v2 (§7): fila ord 0 = base publicada (match_id null) y una fila por partido jugado tras publicarla.
-- Llamar como miembro (results_visible/perf_rows lo exigen). Precisión completa.
create function public.card_v2_rows()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, family text, pos text,
               attrs jsonb, a numeric, d numeric, m numeric, note numeric, h numeric, h_provisional boolean, breakdown jsonb)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  prm jsonb := public.card_params()->'v2';
  v_pr jsonb; v_bb jsonb; b record; r record; k text;
  x numeric; v_bal jsonb; v_b numeric; v_chip numeric; v_ev numeric; v_base numeric; v_mult numeric; v_delta numeric;
  v_attrs jsonb; v_new jsonb; v_bd jsonb; v_d numeric; v_dd int; v_h numeric; v_ord int; v_pos text;
begin
  -- Se materializan una vez (perf_rows y el balance son caros).
  select coalesce(jsonb_agg(jsonb_build_object('player_id', p.player_id, 'match_id', p.match_id, 'played_on', p.played_on,
                                               'jornada', p.jornada, 'score', p.score)), '[]')
    into v_pr from public.perf_rows() p;
  select coalesce(jsonb_agg(to_jsonb(c)), '[]') into v_bb from public.card_badge_balance() c;
  for b in
    select distinct on (ci.player_id) ci.player_id pid, ci.family fam, ci.position pos0, ci.attrs at0, c.published_at pub
      from public.card_initial ci
      join public.card_campaigns c on c.id = ci.campaign_id and c.status = 'published'
      join public.players pl on pl.id = ci.player_id and pl.active and not pl.pending and pl.user_id is not null
     where not exists (select 1 from jsonb_each_text(ci.status) s where s.value <> 'ok')
     order by ci.player_id, c.published_at desc
  loop
    v_attrs := b.at0; v_d := public.card_weighted(v_attrs, b.pos0); v_ord := 0;
    player_id := b.pid; match_id := null; played_on := b.pub::date; jornada := null; ord := 0; family := b.fam;
    pos := b.pos0; attrs := v_attrs; a := v_d; d := v_d; m := v_d; note := null; h := null; h_provisional := null;
    breakdown := null;
    return next;
    for r in
      select mt.id mid, mt.played_on pon, mt.jornada jor, coalesce(at.goalkeeper, false) gkp, mt.goals_against ga,
             (select count(*) from public.attendance a2 where a2.match_id = mt.id and a2.goalkeeper) gks,
             rp.match_id is not null has_rep, coalesce(rp.goals, 0) goals, coalesce(rp.pen_missed, 0) pen_missed,
             coalesce(rp.assists, 0) assists, coalesce(rp.pen_committed, 0) pen_committed, coalesce(rp.own_goals, 0) own_goals,
             (select p.score from jsonb_to_recordset(v_pr) p(player_id uuid, match_id uuid, score numeric)
               where p.player_id = b.pid and p.match_id = mt.id) sc,
             hh.hv, hh.hn,
             (select coalesce(jsonb_object_agg(c.attr, jsonb_build_array(c.p, c.q, c.n)), '{}')
                from jsonb_to_recordset(v_bb) c(match_id uuid, target_id uuid, family text, attr text, p int, q int, n int)
               where c.match_id = mt.id and c.target_id = b.pid and c.family = b.fam) bal,
             -- posición de campo vigente; si no hay ninguna anterior, la primera conocida
             (select cp.pos from public.card_positions cp where cp.player_id = b.pid and cp.pos <> 'POR'
               order by cp.since <= mt.played_on + coalesce(mt.kickoff, time '00:00') desc,
                        case when cp.since <= mt.played_on + coalesce(mt.kickoff, time '00:00') then cp.since end desc nulls last,
                        cp.since limit 1) cpos
        from public.attendance at
        join public.matches mt on mt.id = at.match_id and mt.published and mt.finished and not mt.cancelled
        left join public.match_reports rp on rp.match_id = at.match_id and rp.player_id = at.player_id
        cross join lateral (
          select avg(q.score) hv, count(*)::int hn from (
            select p.score from jsonb_to_recordset(v_pr) p(player_id uuid, match_id uuid, played_on date, jornada smallint, score numeric)
             where p.player_id = b.pid
               and (p.played_on, coalesce(p.jornada, 32767), p.match_id) < (mt.played_on, coalesce(mt.jornada, 32767), mt.id)
             order by p.played_on desc, coalesce(p.jornada, 32767) desc, p.match_id desc
             limit (prm->>'h_window')::int) q) hh
       where at.player_id = b.pid and at.role = 'played' and public.results_visible(mt.id)
         and mt.played_on + coalesce(mt.kickoff, time '00:00') > b.pub
       order by mt.played_on, mt.jornada nulls last, mt.id
    loop
      v_new := '{}'; v_bd := '{}';
      for k in select jsonb_array_elements_text(prm->'attrs'->b.fam) loop
        x := (v_attrs->>k)::numeric;
        v_bal := r.bal->k;
        v_b := case when v_bal is not null and (v_bal->>2)::int >= public.anon_threshold()
                    then ((v_bal->>0)::numeric - (v_bal->>1)::numeric) / (v_bal->>2)::numeric else 0 end;
        v_chip := sign(v_b) * public.card_step(abs(v_b), prm->'badge_steps');
        -- balance neto con su signo; sin nota oficial, multiplicador 1
        if v_chip <> 0 and r.sc is not null then
          v_chip := v_chip * public.card_mult(r.sc, prm->'note_mult', sign(v_chip)::int);
        end if;
        v_ev := case when not r.has_rep then 0 else case k
                  when 'TIR' then 0.5 * r.goals - 0.5 * r.pen_missed  -- goals ya incluye penalti, falta y chilena
                  when 'PAS' then 0.5 * r.assists
                  when 'DEF' then -0.5 * r.pen_committed - r.own_goals
                  when 'POS' then case when r.gkp and r.ga = 0 and r.gks = 1 then 1 else 0 end
                  when 'SAQ' then case when r.gkp then 0.5 * r.assists else 0 end
                  else 0 end end;
        v_ev := greatest(-(prm->>'ev_cap')::numeric, least((prm->>'ev_cap')::numeric, v_ev));
        v_base := v_chip + v_ev;
        -- portero de campo: no se deducen paradas (§6)
        if v_base = 0 or (b.fam = 'gk' and not r.gkp) then
          v_mult := null; v_delta := 0;
        else
          v_mult := public.card_mult(x, prm->'level_mult', sign(v_base)::int);
          v_delta := greatest(-(prm->>'delta_cap')::numeric, least((prm->>'delta_cap')::numeric, v_base * v_mult));
        end if;
        v_new := v_new || jsonb_build_object(k, greatest(0, least(99, x + v_delta)));
        v_bd := v_bd || jsonb_build_object(k, jsonb_build_object('before', x, 'chip', v_chip, 'ev', v_ev, 'mult', v_mult,
                                                                 'delta', v_delta));
      end loop;
      v_h := coalesce(r.hv, (prm->>'h_default')::numeric);
      v_dd := 0;
      if r.sc is not null then
        v_dd := sign(r.sc - v_h) * public.card_step(abs(r.sc - v_h), prm->'d_steps');
        v_d := greatest(0, least(99, v_d + v_dd));
      end if;
      v_attrs := v_new;
      v_pos := case when b.fam = 'gk' then 'POR' else coalesce(r.cpos, 'MED') end;
      v_ord := v_ord + 1;
      player_id := b.pid; match_id := r.mid; played_on := r.pon; jornada := r.jor; ord := v_ord; family := b.fam;
      pos := v_pos; attrs := v_attrs; a := public.card_weighted(v_attrs, v_pos); d := v_d;
      m := greatest(0, least(99, (prm->'mix'->>0)::numeric * a + (prm->'mix'->>1)::numeric * v_d));
      note := r.sc; h := v_h; h_provisional := r.hn < (prm->>'h_provisional')::int;
      breakdown := v_bd || jsonb_build_object('note', r.sc, 'h', v_h, 'dD', v_dd);
      return next;
    end loop;
  end loop;
end $$;
revoke execute on function public.card_v2_rows() from public, anon, authenticated;

-- ===== Redefinidas (mismas firmas y grants) =====

create or replace function public.card_series()
returns table (player_id uuid, match_id uuid, played_on date, jornada smallint, ord int, overall numeric,
               attrs jsonb, estimated text[], gk boolean, f numeric, score numeric, mvp boolean, dandy boolean, vaya boolean)
language plpgsql stable security definer set search_path = '' as $$
declare v_act date := public.card_activation()::date;
begin
  if v_act is null then
    return query select * from public.card_series_v1();
    return;
  end if;
  -- Con v2: filas v1 anteriores al día de activación (legado: ediciones y trofeos ya ganados) + filas v2 renumeradas.
  return query
    with v1 as materialized (select * from public.card_series_v1() s where s.played_on < v_act),
    k as (select v1.player_id, max(v1.ord) k from v1 group by 1),
    fs as materialized (select * from public.form_series())
    select * from v1
    union all
    select v.player_id, v.match_id, v.played_on, v.jornada, v.ord + coalesce(k.k, 0) + 1, v.m,
           (select jsonb_object_agg(e.key, round(e.value::text::numeric, 2)) from jsonb_each(v.attrs) e),
           '{}'::text[], v.family = 'gk', fs.f, v.note,
           coalesce(fs.mvp, false), coalesce(fs.dandy, false), coalesce(fs.vaya, false)
      from public.card_v2_rows() v
      left join k on k.player_id = v.player_id
      left join fs on fs.player_id = v.player_id and fs.match_id = v.match_id;
end $$;
revoke execute on function public.card_series() from public, anon, authenticated;

create or replace function public.card_editions_from(p_series jsonb)
returns table (player_id uuid, edition text, match_id uuid, played_on date, jornada smallint)
language sql stable security definer set search_path = '' as $$
  with prm as (select public.card_params() p),
  act as (select public.card_activation()::date t),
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
  ), sa as materialized (
    -- 0103: premios del Museo YA revelados (gala); ancla = último partido de su temporada.
    select r.award_key, u.pid, sw.last_match mid
      from public.season_award_results r
      cross join lateral unnest(r.winner_ids) u(pid)
      cross join lateral public.season_window(r.season_id) sw
     where r.revealed_at is not null
       and r.award_key in ('balon_oro', 'los_7_magnificos', 'los_7_jinetes', 'revelacion')
  ), mo as materialized (
    -- 0103: Jugador/Paquete del mes congelados (month_award_results); ancla = último partido del mes.
    select r.last_match mid, a->>'key' k, (h->>'player_id')::uuid pid
      from public.month_award_results r
      cross join lateral jsonb_array_elements(r.awards) a
      cross join lateral jsonb_array_elements(a->'holders') h
     where r.last_match is not null and a->>'key' in ('mejor_puntuacion', 'paquete')
  ), m7 as (
    -- 0103: 7.ª misión cumplida y desclasificada (mismo orden que los trofeos de misiones).
    select x.player_id, x.match_id from (
      select r.player_id, r.match_id,
             row_number() over (partition by r.player_id order by m.played_on, m.jornada nulls last, m.id, r.assignment_id) n
        from public.mission_results(null) r join public.matches m on m.id = r.match_id
       where r.revealed and r.state = 'completed') x
     where x.n = 7
  ), wi as (
    -- 0112: candidatos a Winter (MVP en diciembre-enero); w = invierno (año del enero).
    select sx.player_id, sx.match_id, sx.played_on, extract(year from sx.played_on + interval '1 month') w
      from sx where sx.mvp and extract(month from sx.played_on) in (12, 1)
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
    -- 0112: Winter v1 (cada MVP de diciembre) solo antes de la activación (legado)...
    union all select wi.player_id, 'winter', wi.match_id from wi, act
               where extract(month from wi.played_on) = 12 and (act.t is null or wi.played_on < act.t)
    -- ...y v2 = primer MVP de diciembre-enero por invierno, si ese invierno no tiene ya una Winter v1.
    union all select x.player_id, 'winter', x.match_id from (
                select distinct on (wi.player_id, wi.w) wi.player_id, wi.match_id from wi, act
                 where act.t is not null and wi.played_on >= act.t
                   and not exists (select 1 from wi w1 where w1.player_id = wi.player_id and w1.w = wi.w
                                      and extract(month from w1.played_on) = 12 and w1.played_on < act.t)
                 order by wi.player_id, wi.w, wi.played_on, wi.match_id) x
    -- 0112: Moments (nota >= 9 o chilena), una por partido, solo con v2 activa.
    union all select sx.player_id, 'moments', sx.match_id from sx, act
               where act.t is not null and sx.played_on >= act.t
                 and (sx.score >= 9 or exists (select 1 from public.match_reports rp where rp.match_id = sx.match_id
                                                  and rp.player_id = sx.player_id and rp.bicycle_goals > 0))
    union all select sx.player_id, 'redencion', sx.match_id from sx where sx.mvp and sx.pv
    union all select pre.player_id, 'heroe', pre.match_id from pre, prm
               where pre.mvp and pre.rk <= 3 and pre.cnt >= (prm.p->>'heroe_min')::int
    union all select ab.player_id, 'sinverguenza', ab.match_id from ab, prm where ab.k = (prm.p->'ed'->>'sinverguenza')::int
    union all select ml.player_id, 'wallapop', ml.match_id from ml, prm
               where ml.value_after < (prm.p->'ed'->>'wallapop')::numeric and coalesce(ml.pv, 100) >= (prm.p->'ed'->>'wallapop')::numeric
    union all select mm.player_id, 'black_friday', mm.match_id from public.market_moves_sport(null) mm, prm
               where mm.delta <= (prm.p->'ed'->>'black_friday')::numeric
    union all select mo.pid, case mo.k when 'mejor_puntuacion' then 'potm' else 'wotm' end, mo.mid from mo
    union all select sa.pid, case sa.award_key when 'balon_oro' then 'balon_oro' when 'los_7_magnificos' then 'tots'
                                               when 'los_7_jinetes' then 'wots' else 'futuras' end, sa.mid
                from sa where sa.mid is not null
    union all select lu.player_id, 'leyenda', lu.match_id
                from (select distinct on (l.player_id) l.player_id, l.match_id from public.legend_unlocks l
                       where not l.shame order by l.player_id, l.played_on, l.legend_key) lu
    union all select m7.player_id, 'agente_007', m7.match_id from m7
  )
  select distinct ev.player_id, ev.e, ev.match_id, fm.played_on, fm.jornada
    from ev join ok on ok.id = ev.player_id join fm on fm.id = ev.match_id cross join act cross join prm
   -- 0112 (§4.2): con v2 activa, una edición FIFA posterior exige carta consolidada en esa fecha; lo anterior es legado.
   -- Las Originals quedan congeladas como en v1.
   where act.t is null or fm.played_on < act.t or not (prm.p->'v2'->'fifa' ? ev.e)
      or exists (select 1 from sx where sx.player_id = ev.player_id and sx.played_on >= act.t and sx.played_on <= fm.played_on)
$$;
revoke execute on function public.card_editions_from(jsonb) from public, anon, authenticated;

-- Álbum: con v2, instantánea = fila de la serie con fecha <= evento (null = carta anterior a v2, legacy), familia
-- fifa|originals, temporada de season_of y visible (solo al dueño). Sin v2, salida v1 (+ family/legacy/visible).
create or replace function public.card_album(p_player uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_p uuid := coalesce(p_player, public.me());
  v_act date := public.card_activation()::date;
  v_v2 boolean := v_act is not null;
  v_own boolean := v_p is not distinct from public.me();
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
                else (extract(year from ed.played_on)::int - 1) || '/' || lpad((extract(year from ed.played_on)::int % 100)::text, 2, '0') end season,
           (select so.label from public.season_of(ed.played_on) so) season2
      from ed left join lateral (
        select cs.overall, cs.attrs, cs.gk from cs where cs.played_on <= ed.played_on and (v_act is null or ed.played_on >= v_act)
         order by cs.played_on desc, cs.ord desc limit 1) snap on true
  ), dsp as (select d.edition, d.match_id from public.card_display d where d.player_id = v_p and v_own)
  select jsonb_build_object(
    'editions', coalesce((select jsonb_agg(jsonb_build_object(
        'edition', r.edition, 'match_id', r.match_id, 'jornada', r.jornada, 'played_on', r.played_on,
        'season', case when v_v2 then coalesce(r.season2, r.season) else r.season end,
        'overall', case when v_v2 then round(r.overall) else round(coalesce(r.overall, (prm.p->>'start')::numeric)) end,
        'rarity', case when v_v2 and r.overall is null then null
                       when v_v2 then public.card_rarity(round(r.overall))
                       else public.card_rarity(coalesce(r.overall, (prm.p->>'start')::numeric)) end,
        'gk', r.gk, 'attrs', r.attrs,
        'family', case when prm.p->'v2'->'fifa' ? r.edition then 'fifa' else 'originals' end,
        'legacy', v_v2 and r.overall is null)
        || case when v_own then jsonb_build_object('visible', exists (select 1 from dsp where dsp.edition = r.edition
                                                                         and dsp.match_id = r.match_id)) else '{}' end
        order by r.played_on desc, r.edition) from er r), '[]'),
    'pending', coalesce((select jsonb_agg(k) from jsonb_array_elements_text(
                           case when v_v2 then prm.p->'v2'->'fifa' else prm.p->'editions' end) k
                          where k not in (select edition from ed)), '[]'))
    into v from prm;
  return v;
end $$;
revoke execute on function public.card_album(uuid) from public, anon;
grant execute on function public.card_album(uuid) to authenticated;

-- Carta actual. Sin v2: salida v1 + version 1. Con v2: base derivada (consolidada), provisional (card_initial sin
-- evolución ni ediciones) o sin_datos (overall null, nunca 60). No expone d ni a.
create or replace function public.player_card(p_player uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_p uuid := coalesce(p_player, public.me());
  v jsonb;
  v_rows jsonb;
  v_ci record;
  v_status text;
  v_attrs jsonb;
  v_m numeric;
  v_pos text;
  v_fam text;
  v_now text;
  v_disp record;
  v_snap jsonb;
begin
  if not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from public.players where id = v_p and active and not pending and user_id is not null) then
    return null;
  end if;
  if public.card_activation() is null then
    with prm as (select public.card_params() p),
    cs as materialized (select * from public.card_series() s where s.player_id = v_p),
    cur as (select * from cs order by ord desc limit 1)
    select jsonb_build_object(
      'player_id', v_p,
      'version', 1,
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
  end if;

  select ci.family, ci.position, ci.attrs, ci.status into v_ci
    from public.card_initial ci join public.card_campaigns c on c.id = ci.campaign_id and c.status = 'published'
   where ci.player_id = v_p order by c.published_at desc limit 1;
  select jsonb_agg(to_jsonb(x) - 'a' - 'd' - 'breakdown' order by x.ord) into v_rows
    from public.card_v2_rows() x where x.player_id = v_p;
  if v_rows is not null then
    v_status := 'consolidada'; v_attrs := v_rows->-1->'attrs'; v_m := (v_rows->-1->>'m')::numeric;
    v_pos := v_rows->-1->>'pos'; v_fam := v_rows->-1->>'family';
  elsif v_ci.status is not null and exists (select 1 from jsonb_each_text(v_ci.status) s where s.value <> 'none') then
    v_status := 'provisional'; v_attrs := v_ci.attrs; v_m := public.card_weighted(v_ci.attrs, v_ci.position);
    v_pos := v_ci.position; v_fam := v_ci.family;
  else
    v_status := 'sin_datos'; v_fam := v_ci.family; v_pos := v_ci.position;
  end if;
  select public.card_pos(pl.positions[1]::text) into v_now from public.players pl where pl.id = v_p;
  v_pos := coalesce(v_pos, v_now);
  v_fam := coalesce(v_fam, case when v_now = 'POR' then 'gk' else 'field' end);

  select d.edition, d.match_id into v_disp from public.card_display d where d.player_id = v_p;
  if found then
    select e - 'visible' into v_snap from jsonb_array_elements(public.card_album(v_p)->'editions') e
     where e->>'edition' = v_disp.edition and (e->>'match_id')::uuid = v_disp.match_id limit 1;
  end if;

  v := jsonb_build_object(
    'player_id', v_p,
    'version', 2,
    'status', v_status,
    'attr_status', v_ci.status,
    'overall', round(v_m),
    'rarity', case when v_m is not null then public.card_rarity(round(v_m)) end,
    'gk', v_fam = 'gk',
    'attrs', (select jsonb_object_agg(e.key, case when jsonb_typeof(e.value) = 'number' then round(e.value::text::numeric, 2) end)
                from jsonb_each(v_attrs) e),
    'estimated', '[]'::jsonb,
    'position', v_pos,
    'n', greatest(coalesce(jsonb_array_length(v_rows), 0) - 1, 0),
    'provisional', v_status <> 'consolidada',
    'max', (select round(max((e->>'m')::numeric)) from jsonb_array_elements(v_rows) e),
    'min', (select round(min((e->>'m')::numeric)) from jsonb_array_elements(v_rows) e),
    'initial', round((v_rows->0->>'m')::numeric),
    'delta_last', case when jsonb_array_length(v_rows) > 1
                       then round((v_rows->-1->>'m')::numeric) - round((v_rows->-2->>'m')::numeric) end,
    'history', coalesce((select jsonb_agg(jsonb_build_object('match_id', e->'match_id', 'jornada', e->'jornada',
                 'played_on', e->'played_on', 'overall', round((e->>'m')::numeric, 1)) order by (e->>'ord')::int)
                 from jsonb_array_elements(v_rows) e), '[]'),
    'recalibration_needed', v_ci.family is not null and v_ci.family <> case when v_now = 'POR' then 'gk' else 'field' end,
    'campaign_pending', exists (select 1 from public.card_campaign_targets t join public.card_campaigns c on c.id = t.campaign_id
                                 where t.player_id = v_p and c.status in ('draft', 'open', 'closed')),
    'display', v_snap);
  if v_p = public.me() then
    v := v || jsonb_build_object('display_invalid', v_disp.edition is not null and v_snap is null);
  end if;
  return v;
end $$;
revoke execute on function public.player_card(uuid) from public, anon;
grant execute on function public.player_card(uuid) to authenticated;

-- ===== RPCs =====

-- Solo admin. 'initial' sin p_targets = activos con cuenta, no pendientes, con posición y sin card_initial.
create function public.card_campaign_create(p_kind text, p_targets uuid[] default null, p_min_votes smallint default 5,
                                            p_closes_at timestamptz default null)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  if p_kind is null or p_kind not in ('initial', 'recalibration') then raise exception 'Tipo de campaña no válido.'; end if;
  if p_min_votes is null or p_min_votes not between 3 and 15 then raise exception 'El mínimo debe estar entre 3 y 15.'; end if;
  if p_kind = 'recalibration' and coalesce(cardinality(p_targets), 0) = 0 then
    raise exception 'La recalibración necesita jugadores.';
  end if;
  begin
    insert into public.card_campaigns (kind, min_votes, closes_at, created_by)
    values (p_kind, p_min_votes, p_closes_at, public.me()) returning id into v_id;
  exception when unique_violation then
    raise exception 'Ya hay una campaña de cartas en curso.';
  end;
  insert into public.card_campaign_targets (campaign_id, player_id, family, position)
  select v_id, pl.id, case when pl.positions[1] = 'POR' then 'gk' else 'field' end, public.card_pos(pl.positions[1]::text)
    from public.players pl
   where pl.active and not pl.pending and pl.user_id is not null and cardinality(pl.positions) >= 1
     and case when p_targets is null then not exists (select 1 from public.card_initial ci where ci.player_id = pl.id)
              else pl.id = any(p_targets) end;
  if not found then raise exception 'No hay jugadores para valorar.'; end if;
  return v_id;
end $$;
revoke execute on function public.card_campaign_create(text, uuid[], smallint, timestamptz) from public, anon;
grant execute on function public.card_campaign_create(text, uuid[], smallint, timestamptz) to authenticated;

-- Solo admin. open | close | reopen (solo objetivos con algún atributo < min_votes) | publish (una vez; borra votos y
-- recibos) | cancel (borra votos y recibos). for update: espera a los card_vote en curso (for share).
create function public.card_campaign_session(p_campaign uuid, p_action text, p_closes_at timestamptz default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c record;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into c from public.card_campaigns where id = p_campaign for update;
  if not found then raise exception 'Campaña no encontrada.'; end if;
  if p_action = 'open' then
    if c.status <> 'draft' then raise exception 'La campaña ya se abrió.'; end if;
    if coalesce(p_closes_at, c.closes_at) is null or coalesce(p_closes_at, c.closes_at) <= now() then
      raise exception 'Indica un cierre futuro.';
    end if;
    update public.card_campaigns set status = 'open', opened_at = now(), closes_at = coalesce(p_closes_at, c.closes_at)
     where id = p_campaign;
  elsif p_action = 'close' then
    if c.status <> 'open' then raise exception 'La campaña no está abierta.'; end if;
    update public.card_campaigns set status = 'closed' where id = p_campaign;
  elsif p_action = 'reopen' then
    if c.status <> 'closed' then raise exception 'La campaña no está cerrada.'; end if;
    if p_closes_at is null or p_closes_at <= now() then raise exception 'Indica un cierre futuro.'; end if;
    update public.card_campaign_targets t
       set reopened = exists (select 1 from public.card_campaign_compute(p_campaign) x, jsonb_each_text(x.status) s
                               where x.player_id = t.player_id and s.value <> 'ok')
     where t.campaign_id = p_campaign;
    if not exists (select 1 from public.card_campaign_targets where campaign_id = p_campaign and reopened) then
      raise exception 'No hay atributos por debajo del mínimo.';
    end if;
    update public.card_campaigns set status = 'open', complementary = true, closes_at = p_closes_at where id = p_campaign;
  elsif p_action = 'publish' then
    if c.status <> 'closed' then raise exception 'La campaña no está cerrada.'; end if;
    insert into public.card_initial (campaign_id, player_id, family, position, attrs, status)
    select p_campaign, x.player_id, x.family, x.pos, x.attrs, x.status from public.card_campaign_compute(p_campaign) x;
    delete from public.card_votes where campaign_id = p_campaign;
    delete from public.card_vote_receipts where campaign_id = p_campaign;
    update public.card_campaigns set status = 'published', published_at = now() where id = p_campaign;
  elsif p_action = 'cancel' then
    if c.status not in ('draft', 'open', 'closed') then raise exception 'La campaña ya terminó.'; end if;
    delete from public.card_votes where campaign_id = p_campaign;
    delete from public.card_vote_receipts where campaign_id = p_campaign;
    update public.card_campaigns set status = 'cancelled' where id = p_campaign;
  else
    raise exception 'Acción no válida.';
  end if;
  return (select jsonb_build_object('status', status, 'closes_at', closes_at) from public.card_campaigns where id = p_campaign);
end $$;
revoke execute on function public.card_campaign_session(uuid, text, timestamptz) from public, anon;
grant execute on function public.card_campaign_session(uuid, text, timestamptz) to authenticated;

-- Solo admin. NUNCA recibos, votos, participación ni medias; short solo con la campaña cerrada.
create function public.card_campaign_status(p_campaign uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare c record;
begin
  if not public.is_admin() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into c from public.card_campaigns
   where id = p_campaign or (p_campaign is null and status in ('draft', 'open', 'closed'))
   order by created_at desc limit 1;
  if not found then return null; end if;
  return jsonb_build_object(
    'id', c.id, 'kind', c.kind, 'status', c.status, 'min_votes', c.min_votes, 'closes_at', c.closes_at,
    'targets', coalesce((select jsonb_agg(jsonb_build_object('player_id', t.player_id, 'display_name', pl.display_name,
                           'family', t.family) order by pl.display_name)
                          from public.card_campaign_targets t join public.players pl on pl.id = t.player_id
                         where t.campaign_id = c.id), '[]'),
    'short', case when c.status = 'closed' then coalesce((
               select jsonb_agg(jsonb_build_object('player_id', x.player_id, 'attrs', x.attrs))
                 from (select cc.player_id, jsonb_agg(s.key order by s.key) attrs
                         from public.card_campaign_compute(c.id) cc, jsonb_each_text(cc.status) s
                        where s.value <> 'ok' group by cc.player_id) x), '[]') end);
end $$;
revoke execute on function public.card_campaign_status(uuid) from public, anon;
grant execute on function public.card_campaign_status(uuid) to authenticated;

-- Miembro: campaña abierta y en plazo; sin él mismo (en la complementaria solo los reabiertos). done = progreso PROPIO.
create function public.my_card_campaign()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_me uuid := public.me(); c record;
begin
  if v_me is null or not public.is_member() then return null; end if;
  select * into c from public.card_campaigns where status = 'open' and now() < closes_at limit 1;
  if not found then return null; end if;
  return jsonb_build_object('campaign_id', c.id, 'closes_at', c.closes_at, 'complementary', c.complementary,
    'targets', coalesce((select jsonb_agg(jsonb_build_object('player_id', t.player_id, 'display_name', pl.display_name,
                   'avatar_path', pl.avatar_path, 'family', t.family, 'position', t.position,
                   'done', exists (select 1 from public.card_vote_receipts r
                                    where r.campaign_id = c.id and r.voter_id = v_me and r.target_id = t.player_id))
                   order by pl.display_name)
                 from public.card_campaign_targets t join public.players pl on pl.id = t.player_id
                where t.campaign_id = c.id and t.player_id <> v_me and (not c.complementary or t.reopened)), '[]'));
end $$;
revoke execute on function public.my_card_campaign() from public, anon;
grant execute on function public.my_card_campaign() to authenticated;

-- Miembro activo con cuenta y no pendiente. Exactamente las 6 claves de la familia, entero 0-99 o null («No tengo
-- criterio»). Recibo primero (PK = sin voto doble) y voto sin votante en la misma transacción. Definitivo.
create function public.card_vote(p_campaign uuid, p_target uuid, p_attrs jsonb)
returns void
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me(); c record; t record;
begin
  -- me() exige cuenta; un pendiente no tiene cuenta (players_pending_no_user)
  if v_me is null or not public.is_member() then raise exception 'sin permiso' using errcode = '42501'; end if;
  select * into c from public.card_campaigns where id = p_campaign for share;
  if not found or c.status <> 'open' or now() >= c.closes_at then raise exception 'La campaña no está abierta.'; end if;
  if p_target = v_me then raise exception 'No puedes valorarte a ti mismo.'; end if;
  select * into t from public.card_campaign_targets where campaign_id = p_campaign and player_id = p_target;
  if not found or (c.complementary and not t.reopened) then raise exception 'Ese jugador no está en la campaña.'; end if;
  if p_attrs is null or jsonb_typeof(p_attrs) <> 'object'
     or (select array_agg(k order by k) from jsonb_object_keys(p_attrs) k)
        is distinct from (select array_agg(k order by k) from jsonb_array_elements_text(public.card_params()->'v2'->'attrs'->t.family) k)
     or exists (select 1 from jsonb_each(p_attrs) e
                 where jsonb_typeof(e.value) <> 'null'
                   and (jsonb_typeof(e.value) <> 'number' or e.value::text::numeric not between 0 and 99
                        or e.value::text::numeric <> trunc(e.value::text::numeric))) then
    raise exception 'Valoración no válida.';
  end if;
  begin
    insert into public.card_vote_receipts (campaign_id, voter_id, target_id) values (p_campaign, v_me, p_target);
  exception when unique_violation then
    raise exception 'Ya valoraste a este compañero.' using errcode = '23505';
  end;
  insert into public.card_votes (campaign_id, target_id, attrs) values (p_campaign, p_target, p_attrs);
end $$;
revoke execute on function public.card_vote(uuid, uuid, jsonb) from public, anon;
grant execute on function public.card_vote(uuid, uuid, jsonb) to authenticated;

-- Miembro, solo su propia carta. null = base. Mismo error para edición inexistente o ajena.
create function public.set_card_display(p_edition text default null, p_match uuid default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_me uuid := public.me();
begin
  if v_me is null or not public.is_member()
     or not exists (select 1 from public.players where id = v_me and active and not pending and user_id is not null) then
    raise exception 'sin permiso' using errcode = '42501';
  end if;
  if p_edition is null then
    delete from public.card_display where player_id = v_me;
    return jsonb_build_object('edition', null, 'match_id', null);
  end if;
  if not exists (select 1 from public.card_editions_from(public.card_series_json()) e
                  where e.player_id = v_me and e.edition = p_edition and e.match_id = p_match) then
    raise exception 'Esa carta no está en tu colección.';
  end if;
  insert into public.card_display (player_id, edition, match_id) values (v_me, p_edition, p_match)
  on conflict (player_id) do update set edition = excluded.edition, match_id = excluded.match_id, updated_at = now();
  return jsonb_build_object('edition', p_edition, 'match_id', p_match);
end $$;
revoke execute on function public.set_card_display(text, uuid) from public, anon;
grant execute on function public.set_card_display(text, uuid) to authenticated;
