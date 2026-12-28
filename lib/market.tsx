import type { createClient } from "@/lib/supabase/server";
import { StatusCard } from "@/lib/market-card";
import MarketInfo from "@/app/(app)/clasificacion/market-info";
import ValueChart, { type ChartPoint } from "@/app/(app)/jugadores/[id]/value-chart";

type Db = Awaited<ReturnType<typeof createClient>>;

// Valor de mercado (derivado en SQL: market_values / market_value_history, migración 0040).
export type MarketValue = {
  player_id: string; value: number; prev_value: number; delta_last: number | null; pct_last: number | null;
  trend: "up" | "down" | "flat"; trend_matches: number; accel: "keep" | "slow"; status: string; form_avg: number | null;
};
export type MarketMove = { match_id: string; jornada: number | null; played_on: string; delta: number; value_after: number };

// Estatus (mismo orden y límites que market_status en SQL, 0082) → tarjeta en public/market/<key>.webp (componente StatusCard).
const STATUS: [min: number, name: string, key: string][] = [
  [1000, "Jeque de los Zarrapas", "jeque_zarrapas"],
  [750, "El fútbol le debe una Champions", "debe_champions"],
  [600, "El elegido", "el_elegido"],
  [500, "Dios del fútbol municipal", "dios_futbol_municipal"],
  [450, "Patrimonio de la humanidad", "patrimonio_humanidad"],
  [400, "Patrimonio de Las Rozas", "patrimonio_rozas"],
  [350, "Leyenda de los Zarrapas", "leyenda_zarrapas"],
  [300, "Balón de Oro municipal", "balon_oro_municipal"],
  [275, "Candidato al Balón de Oro", "candidato_balon_oro"],
  [250, "Ídolo de masas", "idolo_masas"],
  [225, "Galáctico de Las Rozas", "galactico_municipal"],
  [200, "Estrella municipal", "estrella_municipal"],
  [180, "Jugador franquicia", "jugador_franquicia"],
  [165, "Jugón de barrio", "jugon_barrio"],
  [150, "Revelación de la temporada", "revelacion_temporada"],
  [140, "Titular indiscutible", "titular_indiscutible"],
  [130, "Titular por méritos propios", "titular_meritos"],
  [120, "Jugador aprovechable", "jugador_aprovechable"],
  [110, "Cumplidor municipal", "cumplidor_municipal"],
  [100, "Futbolista de barrio", "futbolista_barrio"],
  [90, "Futbolista de dudosa calidad", "dudosa_calidad"],
  [80, "Promesa estrellada", "promesa_estrellada"],
  [70, "Calientabanquillos", "calientabanquillos"],
  [60, "Amigo del entrenador", "amigo_entrenador"],
  [50, "Transferible", "transferible"],
  [40, "Fichaje de Temu", "fichaje_temu"],
  [30, "Paquete certificado", "paquete_certificado"],
  [20, "Cono con ficha federativa", "cono_federativo"],
  [10, "Estorbo municipal", "estorbo_municipal"],
  [0, "Exfutbolista", "exfutbolista"],
  [-Infinity, "Deuda para el club", "deuda_club"],
];
export const statusKey = (name: string) => STATUS.find((s) => s[1] === name)?.[2] ?? "exfutbolista";
export const marketStatus = (v: number) => (STATUS.find((s) => v >= s[0]) ?? STATUS[STATUS.length - 1])[1];
// Color de carta FIFA por rango de valor (mínimo del estado): anillo del icono de estado.
const TIERS: [min: number, label: string, ring: string][] = [
  [1000, "Estatus exclusivo", "ring-fuchsia-500"], [500, "Divinidad futbolística", "ring-violet-500"],
  [300, "Leyenda", "ring-sky-400"], [200, "Estrella municipal", "ring-amber-400"],
  [150, "Jugador destacado", "ring-emerald-500"], [100, "Futbolista consolidado", "ring-zinc-400"],
  [50, "En decadencia", "ring-orange-700"], [-Infinity, "Desastre deportivo", "ring-red-600"],
];
export const statusTier = (name: string) => {
  const min = STATUS.find((s) => s[1] === name)?.[0] ?? 0;
  return TIERS.find((t) => min >= t[0]) ?? TIERS[TIERS.length - 1];
};

// "Vales lo mismo que…": umbral más alto <= valor sin la base de 90 € de la inyección de capital (0077), en euros enteros. Más de 190 €: sin equivalencia.
const EQUIV: [number, string][] = [
  [100, "Una televisión para ver fútbol de verdad."],
  [60, "Un mando de PS5."],
  [55, "Una máquina de hacer perritos calientes."],
  [50, "Una freidora de aire."],
  [45, "Una pistola de masaje para tus lesiones imaginarias."],
  [40, "Un altavoz Bluetooth para poner reguetón en el vestuario."],
  [35, "Una máquina de cortar el pelo para arruinarte el flequillo."],
  [30, "Una sandwichera para deportistas de élite."],
  [25, "Un chándal de mercadillo para ocasiones especiales."],
  [24, "Una caja de 24 cervezas."],
  [22, "Un pack de papel higiénico familiar."],
  [20, "Un ambientador de coche y medio depósito de gasolina de un ciclomotor."],
  [18, "Un menú del día con postre y café."],
  [16, "Unas zapatillas de padre divorciado."],
  [14, "Un corte de pelo sin degradado."],
  [12, "Un pollo asado con patatas."],
  [10, "Un décimo de lotería compartido con tu abuela."],
  [9, "Una caja de condones que acabará caducando."],
  [8, "Un ramo de flores de gasolinera."],
  [7, "Un menú infantil con juguete incluido."],
  [6, "Unos calzoncillos de emergencia."],
  [5, "Un kebab de procedencia desconocida."],
  [4, "Un desodorante y una indirecta."],
  [3, "Una foto tuya firmada por ti mismo."],
  [2, "Una aportación para tu retirada deportiva."],
  [1, "La moneda del carrito del Mercadona."],
  [0, "Un abrazo de tu madre después de decepcionarla."],
];
export function marketEquivalence(v: number) {
  if (v > 190) return null;
  const e = Math.floor(v - 90);
  return EQUIV.find(([min]) => e >= min)?.[1] ?? EQUIV[EQUIV.length - 1][1];
}

export const fmtEur = (v: number) => Number(v).toLocaleString("es-ES", { style: "currency", currency: "EUR" });

export function Delta({ d }: { d: number | null }) {
  if (d == null || Number(d) === 0) return null;
  const up = Number(d) > 0;
  return (
    <span className={`text-xs font-semibold ${up ? "text-success" : "text-danger"}`}>
      {up ? "▲ +" : "▼ "}{fmtEur(Number(d))}
    </span>
  );
}

// size = alto de la tarjeta en px (el ancho es 2/3).
export function StatusIcon({ status, size = 54 }: { status: string; size?: number }) {
  const [, tier] = statusTier(status);
  return <StatusCard key={statusKey(status)} k={statusKey(status)} status={status} tier={tier} size={size} />;
}

// Tendencia (estilo Futbolfantasy): "▲ 3 part." + aceleración (raya = se mantiene, ▼ = se frena).
export function Trend({ mv }: { mv: MarketValue }) {
  if (mv.trend === "flat" || !mv.trend_matches) return null;
  const up = mv.trend === "up";
  const n = mv.trend_matches;
  return (
    <span className="inline-flex items-center gap-1 text-xs text-muted">
      <span aria-label={`${up ? "Sube" : "Baja"} ${n} ${n === 1 ? "partido" : "partidos"} seguidos`}>{up ? "▲" : "▼"} {n} part.</span>
      {mv.accel === "slow"
        ? <span role="img" aria-label="Tendencia a la baja" title="Tendencia a la baja" className="text-danger">⌄</span>
        : <span role="img" aria-label="Tendencia estable" title="Tendencia estable" className="text-success">—</span>}
    </span>
  );
}

export const fmtPct = (p: number | null) => (p == null ? "" : `(${Number(p) > 0 ? "+" : ""}${Number(p).toLocaleString("es-ES")} %)`);

// Flecha de forma según la media del último partido visible (sin partido: nada).
export function FormArrow({ avg }: { avg: number | null | undefined }) {
  if (avg == null) return null;
  const a = Number(avg);
  const [ch, cls, label] =
    a <= 0 ? ["💩", "", "Partido nefasto"]
    : a < 4.5 ? ["↓", "text-danger", "En baja forma"]
    : a < 6.5 ? ["→", "text-muted", "Forma estable"]
    : a < 8.5 ? ["↗", "text-success", "Buena forma"]
    : ["↑", "text-sky-400", "En racha"];
  const title = `${label} (último partido: ${a.toLocaleString("es-ES")})`;
  return <span role="img" aria-label={title} title={title} className={`ml-1 shrink-0 font-bold ${cls}`}>{ch}</span>;
}

// Formas de todos los jugadores (un solo RPC, sin N+1).
// strict: la pantalla depende de estos datos y un fallo debe llegar a error.tsx.
export async function marketValues(supabase: Db, strict = false) {
  const { data, error } = await supabase.rpc("market_values", { p_year: null });
  if (error) {
    if (strict) throw new Error(`market_values: ${error.message}`);
    console.error("market_values", error.message);
  }
  return Object.fromEntries(((data ?? []) as MarketValue[]).map((m) => [m.player_id, m]));
}

const SOURCES: Record<string, string> = {
  sport: "Partido", challenge: "Retos", mission: "Misión", goal: "Objetivos", humo: "Humómetro", monthly: "Premio del mes",
  annual: "Gala",
};

// Tarjeta "Valor de mercado" del perfil (propio o ajeno).
export async function MarketCard({ supabase, playerId, mv }: { supabase: Db; playerId: string; mv?: MarketValue; info?: boolean /* obsoleto: el icono ⓘ siempre se muestra */ }) {
  const [{ data }, { data: origins, error }] = await Promise.all([
    supabase.rpc("market_value_history", { p_player: playerId }),
    supabase.rpc("player_market_moves", { p_player: playerId }),
  ]);
  if (error) console.error("player_market_moves", error.message);
  const detail = new Map<string, string[]>();
  for (const o of (origins ?? []) as { match_id: string; source: string; delta: number }[]) {
    const part = `${SOURCES[o.source] ?? o.source} ${Number(o.delta) > 0 ? "+" : ""}${fmtEur(Number(o.delta))}`;
    detail.set(o.match_id, [...(detail.get(o.match_id) ?? []), part]);
  }
  const all = (data ?? []) as MarketMove[]; // más reciente primero
  const moves = all.slice(0, 8);
  const label = (m: MarketMove) => (m.jornada ? `J${m.jornada}` : new Date(m.played_on).toLocaleDateString("es-ES", { day: "numeric", month: "short" }));
  const chrono = [...all].reverse();
  const points: ChartPoint[] = chrono.length
    ? [{ label: "Inicio", value: Number(chrono[0].value_after) - Number(chrono[0].delta), delta: null },
       ...chrono.map((m) => ({ label: label(m), value: Number(m.value_after), delta: Number(m.delta), detail: detail.get(m.match_id)?.join(" · ") }))]
    : [];
  const value = Number(mv?.value ?? moves[0]?.value_after ?? 100);
  const status = mv?.status ?? marketStatus(value);
  const eq = marketEquivalence(value);
  return (
    <section className="card flex flex-col gap-4">
      <div className="flex items-center justify-between gap-2">
        <h2>Valor de mercado</h2>
        <MarketInfo />
      </div>
      <div className="flex items-center gap-3">
        <StatusIcon status={status} size={120} />
        <div className="min-w-0">
          <p className="font-mono text-2xl font-extrabold">{fmtEur(value)}</p>
          {mv && (
            <p className="flex flex-wrap items-center gap-1">
              <Delta d={mv.delta_last} /> <span className="text-xs text-muted">{fmtPct(mv.pct_last)}</span> <Trend mv={mv} />
            </p>
          )}
          <p className="text-sm text-muted">{status}</p>
        </div>
      </div>
      {eq && <p className="text-sm italic">Vales lo mismo que… {eq}</p>}
      <ValueChart points={points} />
      {!!moves.length && (
        <ul className="flex flex-col text-sm">
          {moves.map((m) => (
            <li key={m.match_id} className="grid grid-cols-[3.5rem_minmax(0,1fr)_auto] items-center gap-2 border-b border-line py-1.5 last:border-0">
              <span className="text-muted">{m.jornada ? `J${m.jornada}` : new Date(m.played_on).toLocaleDateString("es-ES")}</span>
              <span className="text-right">{Number(m.delta) ? <Delta d={m.delta} /> : <span className="text-xs text-muted">—</span>}</span>
              <span className="min-w-20 text-right font-mono">{fmtEur(Number(m.value_after))}</span>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
