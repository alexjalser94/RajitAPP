import Link from "next/link";
import { Suspense } from "react";
import { requireMember, signAvatars } from "@/lib/session";
import MarketInfo from "./market-info";
import { Delta, FormArrow, StatusIcon, Trend, fmtEur, fmtPct, marketEquivalence, marketValues } from "@/lib/market";
import { Avatar } from "../../ui";
import { dataSignature } from "@/lib/live-signature";
import { LivePoll } from "../live-poll";
import Loading from "../loading";
import { myOpenVotes } from "@/lib/live-votes";
import type { FormRank, PlayerForm, TeamForm } from "@/lib/form";
import { POSITIONS } from "@/lib/positions";
import { Termometro } from "./termometro";
import { Coleccionistas } from "./coleccionistas";
import { RankBadge, type Level } from "../rank-badge";

type Row = {
  player_id: string;
  display_name: string;
  avatar_path: string | null;
  played: number;
  rated: number;
  avg_score: number | null;
  mvp: number;
  dandy: number;
  vaya_dia: number;
  pos_badges: number;
  neg_badges: number;
};

const TABS = {
  medias: { label: "Medias", value: (r: Row) => r.avg_score ?? -1, fmt: (r: Row) => (r.avg_score == null ? "0" : Number(r.avg_score).toFixed(2).replace(".", ",")) },
  mvp: { label: "MVP 🏆", value: (r: Row) => r.mvp, fmt: (r: Row) => `${r.mvp}` },
  nvp: { label: "ÑVP 🗑️", value: (r: Row) => r.vaya_dia, fmt: (r: Row) => `${r.vaya_dia}` },
  valor: { label: "Valor 💶", value: () => 0, fmt: () => "" },
  forma: { label: "Forma 🌡️", value: () => 0, fmt: () => "" },
  coleccion: { label: "Coleccionistas 🏵️", value: () => 0, fmt: () => "" },
} as const;

// Cabecera y accesos son estáticos (se precargan con el enlace); al cambiar de pestaña solo se recarga la lista.
export default function ClasificacionPage({ searchParams }: PageProps<"/clasificacion">) {
  return (
    <>
      <h1>Clasificación de la temporada</h1>
      <Link href="/mes" className="card flex min-h-14 items-center gap-3 !py-3 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-[var(--brand-tint)] text-xl" aria-hidden>🏅</span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">Premios del mes</span>
          <span className="text-xs text-muted">Jugador, Paquete y el resto de RajitAwards</span>
        </span>
        <span className="text-2xl text-muted" aria-hidden>›</span>
      </Link>
      <Link href="/retos" className="card flex min-h-14 items-center gap-3 !py-3 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-[var(--brand-tint)] text-xl" aria-hidden>⚔️</span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">Ranking de retos</span>
          <span className="text-xs text-muted">Quién gana más duelos</span>
        </span>
        <span className="text-2xl text-muted" aria-hidden>›</span>
      </Link>
      <Link href="/misiones" className="card flex min-h-14 items-center gap-3 !py-3 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-[var(--brand-tint)] text-xl" aria-hidden>🕵️</span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">Misiones secretas</span>
          <span className="text-xs text-muted">Perfil de agente y ranking de XP</span>
        </span>
        <span className="text-2xl text-muted" aria-hidden>›</span>
      </Link>
      <Link href="/records" className="card flex min-h-14 items-center gap-3 !py-3 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-[var(--brand-tint)] text-xl" aria-hidden>📖</span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">Libro de Récords</span>
          <span className="text-xs text-muted">Lo mejor (y lo peor) de la historia</span>
        </span>
        <span className="text-2xl text-muted" aria-hidden>›</span>
      </Link>
      <Link href="/museo" className="card flex min-h-14 items-center gap-3 !py-3 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-[var(--brand-tint)] text-xl" aria-hidden>🏛️</span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">Museo del club</span>
          <span className="text-xs text-muted">Palmarés, leyendas y gala del vestuario</span>
        </span>
        <span className="text-2xl text-muted" aria-hidden>›</span>
      </Link>
      <Link href="/vestuario" className="card flex min-h-14 items-center gap-3 !py-3 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--me-brand)]">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-[var(--brand-tint)] text-xl" aria-hidden>🧪</span>
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="font-semibold">Vestuario</span>
          <span className="text-xs text-muted">Química y mapa de afinidades</span>
        </span>
        <span className="text-2xl text-muted" aria-hidden>›</span>
      </Link>
      <Suspense fallback={<Loading />}>
        <Rankings searchParams={searchParams} />
      </Suspense>
    </>
  );
}

async function Rankings({ searchParams }: Pick<PageProps<"/clasificacion">, "searchParams">) {
  const sp = await searchParams;
  const tab = (typeof sp.t === "string" && sp.t in TABS ? sp.t : "medias") as keyof typeof TABS;
  // Pestaña Valor: orden por valor (defecto), mayores subidas o mayores bajadas.
  const order = sp.o === "sube" || sp.o === "baja" ? sp.o : "valor";
  // Pestaña Forma: posición favorita y solo índices consolidados.
  const pos = POSITIONS.find((p) => p === sp.pos) ?? null;
  const solid = sp.solo === "consolidados";
  const season = sp.o === "temporada";
  return (
    <>
      <nav className="flex flex-wrap gap-2" aria-label="Clasificaciones">
        {(Object.keys(TABS) as (keyof typeof TABS)[]).map((k) => (
          <Link key={k} href={`/clasificacion?t=${k}`} scroll={false}className="chip flex-auto justify-center whitespace-nowrap" aria-pressed={k === tab}>
            {TABS[k].label}
          </Link>
        ))}
      </nav>
      {tab === "valor" && (
        <nav className="flex flex-wrap gap-2" aria-label="Orden del valor de mercado">
          {([["valor", "Valor"], ["sube", "▲ Mayores subidas"], ["baja", "▼ Mayores bajadas"]] as const).map(([k, label]) => (
            <Link key={k} href={`/clasificacion?t=valor${k === "valor" ? "" : `&o=${k}`}`} scroll={false}className="chip min-h-11 flex-1 justify-center text-xs" aria-pressed={k === order}>
              {label}
            </Link>
          ))}
        </nav>
      )}
      <Suspense key={[tab, order, pos, solid, season].join()} fallback={<Loading />}>
        <Ranking tab={tab} order={order} pos={pos} solid={solid} season={season} />
      </Suspense>
    </>
  );
}

type RankingProps = { tab: keyof typeof TABS; order: "valor" | "sube" | "baja"; pos: (typeof POSITIONS)[number] | null; solid: boolean; season: boolean };

async function Ranking({ tab, order, pos, solid, season }: RankingProps) {
  const { supabase, player } = await requireMember();
  const year = new Date().getFullYear();
  // Forma y Coleccionistas tienen su propia lista y no van en directo.
  const own = tab === "forma" || tab === "coleccion";
  // Solo Medias, MVP y ÑVP pintan datos de season_rankings_live.
  const ranked = !own && tab !== "valor";
  // Toda la temporada (0078: p_year se ignora). Incluye los partidos abiertos con >= 3 votos en los que ya voté (0069).
  const [{ data, error }, market, { data: players, error: playersError }, live, { data: forms, error: formsError }, { data: lv, error: lvError }, { data: ranks, error: ranksError }, { data: team, error: teamError }] = await Promise.all([
    ranked ? supabase.rpc("season_rankings_live", { p_year: year }) : Promise.resolve({ data: [], error: null }),
    own ? Promise.resolve({} as Awaited<ReturnType<typeof marketValues>>) : marketValues(supabase, tab === "valor"),
    supabase.from("players").select("id,display_name,avatar_path,positions").eq("active", true),
    ranked ? myOpenVotes(supabase, player.id) : Promise.resolve({ voted: [] as string[], pending: [] as string[] }),
    tab === "forma" ? supabase.rpc("player_form") : Promise.resolve({ data: [], error: null }),
    own ? Promise.resolve({ data: [], error: null }) : supabase.rpc("xp_levels"),
    tab === "forma" ? supabase.rpc("form_rankings") : Promise.resolve({ data: [], error: null }),
    tab === "forma" ? supabase.rpc("team_form") : Promise.resolve({ data: null, error: null }),
  ]);
  // Datos principales de la pestaña mostrada: mejor error.tsx que una tabla a ceros (formsError/ranksError solo existen en Forma).
  const failed = playersError ?? formsError ?? ranksError ?? error;
  if (failed) throw new Error(`clasificacion (${tab}): ${failed.message}`);
  if (lvError) console.error("xp_levels:", lvError.message);
  if (teamError) console.error("team_form:", teamError.message);
  const levels = new Map(((lv ?? []) as Level[]).map((l) => [l.player_id, l]));
  const { value, fmt } = TABS[tab];
  const all = (players ?? []) as { id: string; display_name: string; avatar_path: string | null; positions: string[] }[];
  const byId = new Map(((data ?? []) as Row[]).map((r) => [r.player_id, r]));
  // Todos los jugadores activos salen siempre: sin datos, a 0 (y con su valor de mercado actual).
  const zero = (p: (typeof all)[number]): Row => ({ player_id: p.id, display_name: p.display_name, avatar_path: p.avatar_path, played: 0, rated: 0, avg_score: null, mvp: 0, dandy: 0, vaya_dia: 0, pos_badges: 0, neg_badges: 0 });
  const rows = (tab === "valor" ? all.filter((p) => market[p.id]) : all)
    .map((p) => byId.get(p.id) ?? zero(p))
    .sort((a, b) => {
      if (tab === "valor") {
        const [x, y] = [market[a.player_id], market[b.player_id]];
        const by = order === "valor" ? Number(y.value) - Number(x.value)
          : (order === "sube" ? 1 : -1) * (Number(y.delta_last ?? 0) - Number(x.delta_last ?? 0));
        return by || a.display_name.localeCompare(b.display_name);
      }
      // Desempate de MVP: mejor media de puntos.
      return value(b) - value(a) || (tab === "mvp" ? (b.avg_score ?? -1) - (a.avg_score ?? -1) : 0) || a.display_name.localeCompare(b.display_name);
    });
  const top = Math.max(1, ...rows.map(value));
  const urls = await signAvatars(supabase, (own ? all : rows).map((r) => r.avatar_path));

  return (
    <>
      {tab === "valor" && <MarketInfo label="Valor de mercado" />}
      {tab === "forma" && <Termometro team={team as TeamForm | null} players={all} forms={(forms ?? []) as PlayerForm[]} ranks={(ranks ?? []) as FormRank[]} pos={pos} solid={solid} urls={urls} meId={player.id} />}
      {tab === "coleccion" && <Coleccionistas supabase={supabase} season={season} players={all} urls={urls} meId={player.id} />}
      {ranked && live.pending.length > 0 && <p className="card text-sm text-muted">Vota para ver el ranking en directo.</p>}
      {ranked && live.voted.length > 0 && <LivePoll rpc="season_rankings_live" args={{ p_year: year }} signature={dataSignature(data)} />}
      {own ? null : !rows.length ? (
        <p className="card text-sm text-muted">Aún no hay datos visibles esta temporada.</p>
      ) : (
        <ol className="card flex flex-col gap-1">
          {rows.map((r, i) => {
            const me = r.player_id === player.id;
            const medal = i < 3 && (tab === "valor" || value(r) > 0) ? ["🥇", "🥈", "🥉"][i] : null;
            const mv = market[r.player_id];
            const l = levels.get(r.player_id);
            return (
              <li key={r.player_id} className={`row rounded-xl px-2 py-2 ${me ? "bg-[var(--brand-tint)] font-semibold text-accent" : ""}`}>
                <div className="flex items-center gap-2">
                  <span className={`min-w-5 shrink-0 text-center font-mono ${medal ? "text-lg" : "text-muted"}`} aria-label={`Puesto ${i + 1}`}>{medal ?? i + 1}</span>
                  <Avatar url={urls[r.avatar_path ?? ""]} name={r.display_name} size={i < 3 ? 40 : 32} />
                  <Link href={`/jugadores/${r.player_id}`} className="flex min-h-11 min-w-0 flex-1 items-center">
                    <span className="line-clamp-2 min-w-0 text-sm [overflow-wrap:anywhere]">{r.display_name}{me ? " (tú)" : ""}</span>
                    <FormArrow avg={mv?.form_avg} />
                  </Link>
                  {l && <RankBadge level={l.level} prestige={l.prestige} />}
                  {tab === "valor" ? (
                    <span className="flex shrink-0 flex-col items-end">
                      <span className="font-mono font-extrabold">{fmtEur(Number(mv.value))}</span>
                      <span className="text-xs text-muted">ant. {fmtEur(Number(mv.prev_value))}</span>
                      <span className="flex flex-col items-end"><Delta d={mv.delta_last} /><span className="text-[10px] text-muted">{fmtPct(mv.pct_last)}</span></span>
                      <Trend mv={mv} />
                    </span>
                  ) : (
                    <>
                      <span className="flex shrink-0 flex-col items-end">
                        <span className={`min-w-12 text-right font-mono font-extrabold ${medal ? "text-xl" : ""}`}>{fmt(r)}</span>
                        <span className="whitespace-nowrap text-[11px] text-muted">{r.played} PJ</span>
                        {mv && <span className="whitespace-nowrap text-[11px] text-muted">{fmtEur(Number(mv.value))}</span>}
                      </span>
                    </>
                  )}
                </div>
                {tab === "valor" && (
                  <details className="mt-1 break-words pl-9 text-xs text-muted">
                    <summary className="flex min-h-11 cursor-pointer items-center gap-2">
                      <StatusIcon status={mv.status} size={36} /> {mv.status}
                    </summary>
                    {marketEquivalence(Number(mv.value)) && <p className="italic">Vale lo mismo que… {marketEquivalence(Number(mv.value))}</p>}
                  </details>
                )}
                {tab !== "medias" && tab !== "valor" && (
                  <div className="bar mt-2" aria-hidden>
                    <i style={{ transform: `scaleX(${value(r) / top})` }} />
                  </div>
                )}
              </li>
            );
          })}
        </ol>
      )}
    </>
  );
}
