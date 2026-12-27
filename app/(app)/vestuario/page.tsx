import Link from "next/link";
import { requireMember } from "@/lib/session";
import { BANDS, affinityColor, affinityLabel, type AffinityPair, type AffinityRankings } from "@/lib/affinity";
import { Gauge } from "../gauge";

type P = { id: string; display_name: string };
const R = 120; // radio del mapa (viewBox 300x300)

// Vestuario (0093): mapa de afinidades y rankings solo con datos públicos; parejas y posiciones, sin cifras de origen.
export default async function VestuarioPage({ searchParams }: PageProps<"/vestuario">) {
  const sp = await searchParams;
  const { supabase, player: me } = await requireMember();
  const one = (v: string | string[] | undefined) => (typeof v === "string" ? v : undefined);
  const { data: seasonRows } = await supabase.rpc("season_list");
  const seasons = (seasonRows ?? []) as { id: number; label: string; is_current: boolean }[];
  // ?t=id | all; por defecto la temporada en curso.
  const t = one(sp.t);
  const season = t === "all" ? null : (seasons.find((s) => String(s.id) === t) ?? seasons.find((s) => s.is_current))?.id ?? null;
  const [{ data, error }, { data: players, error: playersError }] = await Promise.all([
    supabase.rpc("affinity_rankings", { p_season: season }),
    supabase.from("players").select("id,display_name").eq("active", true).eq("pending", false).order("display_name"),
  ]);
  if (error) console.error("affinity_rankings", error.message);
  if (playersError) console.error("vestuario players", playersError.message);
  const rk = data as AffinityRankings | null;
  const ps = (players ?? []) as P[];
  const name = new Map(ps.map((p) => [p.id, p.display_name]));
  const pairs = (rk?.pairs ?? []).filter((x) => name.has(x.a) && name.has(x.b));
  const nodes = ps.filter((p) => pairs.some((x) => x.a === p.id || x.b === p.id));
  const pos = new Map(nodes.map((p, i) => {
    const t = (2 * Math.PI * i) / nodes.length - Math.PI / 2;
    return [p.id, { x: 150 + R * Math.cos(t), y: 150 + R * Math.sin(t) }];
  }));
  const a = one(sp.a) ?? me.id;
  const vs = one(sp.vs);
  const cmp = vs ? pairs.find((x) => (x.a === a && x.b === vs) || (x.a === vs && x.b === a)) : undefined;
  const pairText = (x: AffinityPair) => `${name.get(x.a) ?? "?"} y ${name.get(x.b) ?? "?"}`;
  const list = (title: string, items: string[], id: string) => !!items.length && (
    <section className="card space-y-1" data-testid={id}>
      <h2 className="font-semibold">{title}</h2>
      <ol className="list-decimal space-y-1 pl-5 text-sm">{items.map((t, i) => <li key={i}>{t}</li>)}</ol>
    </section>
  );
  return (
    <>
      <Link href="/clasificacion" className="inline-flex min-h-11 items-center text-sm text-muted">← Clasificación</Link>
      <h1>Vestuario</h1>
      <p className="text-sm text-muted">Química según asistencias, partidos jugados juntos, titularidades y retos. Nada de notas ni votos.</p>
      <Link href="/vestuario/adn" className="btn-ghost min-h-11 w-full text-center">🧬 ADN de la plantilla</Link>
      <form className="card space-y-2" data-testid="vestuario-comparador">
        <h2 className="font-semibold">Química de una pareja</h2>
        <div className="flex flex-wrap gap-2">
          <select name="t" defaultValue={season ?? "all"} aria-label="Temporada" className="min-h-11 flex-1">
            {seasons.map((s) => <option key={s.id} value={s.id}>{s.label}</option>)}
            <option value="all">Histórico</option>
          </select>
          <select name="a" defaultValue={a} aria-label="Jugador A" className="min-h-11 flex-1">
            {ps.map((p) => <option key={p.id} value={p.id}>{p.display_name}</option>)}
          </select>
          <select name="vs" defaultValue={vs ?? ""} aria-label="Jugador B" className="min-h-11 flex-1">
            <option value="">Elige…</option>
            {ps.map((p) => <option key={p.id} value={p.id}>{p.display_name}</option>)}
          </select>
          <button className="btn min-h-11">Ver</button>
        </div>
        {vs && (
          <div className="text-center" data-testid="vestuario-resultado">
            <Gauge value={cmp?.index ?? null} text={affinityLabel(cmp?.index) ?? "Sin datos suficientes"} zones={BANDS} title="Química" />
            <p className={cmp ? "font-semibold" : "text-sm text-muted"}>{affinityLabel(cmp?.index) ?? "Sin datos suficientes."}</p>
          </div>
        )}
      </form>
      {list("Archienemigos", (rk?.archienemigos ?? []).map(pairText), "rk-archienemigos")}
      {error || playersError ? (
        <p className="card text-muted" role="alert">No se ha podido cargar el vestuario. Inténtalo de nuevo.</p>
      ) : !pairs.length ? (
        <p className="card text-muted" data-testid="vestuario-vacio">Todavía faltan partidos para conocer las relaciones: hacen falta 5 jugados juntos.</p>
      ) : (
        <>
          <svg viewBox="0 0 300 300" className="card w-full" role="img" aria-label="Mapa de afinidades del vestuario" data-testid="vestuario-mapa">
            {pairs.map((x) => {
              const p1 = pos.get(x.a)!, p2 = pos.get(x.b)!;
              return <line key={`${x.a}-${x.b}`} x1={p1.x} y1={p1.y} x2={p2.x} y2={p2.y} stroke={affinityColor(x.index)}
                           strokeWidth={1 + Math.abs(x.index - 50) / 10} strokeOpacity={0.8}><title>{`${pairText(x)}: ${affinityLabel(x.index)}`}</title></line>;
            })}
            {nodes.map((p) => {
              const q = pos.get(p.id)!;
              return (
                <g key={p.id}>
                  <circle cx={q.x} cy={q.y} r={6} fill="currentColor" />
                  <text x={q.x} y={q.y + (q.y < 150 ? -10 : 18)} textAnchor="middle" fontSize={10} fill="currentColor">{p.display_name}</text>
                </g>
              );
            })}
          </svg>
          {list("Los inseparables", (rk?.inseparables ?? []).map(pairText), "rk-inseparables")}
          {list("Oliver y Benji", (rk?.oliver_benji ?? []).map(pairText), "rk-oliver")}
          {list("Los enchufados", (rk?.enchufados ?? []).map((x) => `${name.get(x.player_id) ?? "?"} (con ${name.get(x.coach_id) ?? "?"} de DT)`), "rk-enchufados")}
          {list("Los más queridos", (rk?.mas_queridos ?? []).map((id) => name.get(id) ?? "?"), "rk-queridos")}
          {list("Los menos queridos", (rk?.menos_queridos ?? []).map((id) => name.get(id) ?? "?"), "rk-menos")}
        </>
      )}
    </>
  );
}
