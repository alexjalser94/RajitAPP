import { notFound } from "next/navigation";
import { requireMember, signAvatars, type Player } from "@/lib/session";
import { positionsText } from "@/lib/positions";
import { Avatar } from "../../../ui";
import { PlayerFeedback, type Feedback } from "./feedback";
import { FormArrow, MarketCard, StatusIcon, marketValues } from "@/lib/market";

type Wrapped = {
  played: number; rated: number; avg_score: number | null; rank: number | null; ranked: number;
  awards: { mvp: number; dandy: number; vaya_dia: number };
  best: { opponent: string; score: number } | null; worst: { opponent: string; score: number } | null;
  reports: Record<string, number> | null; // solo el propio jugador
};
const n1 = (v: number | null | undefined) => (v == null ? "—" : Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 }));

// Perfil público dentro del equipo (cualquier miembro ve a cualquier jugador). Trofeos: solo los propios (RLS).
export default async function JugadorPage({ params }: PageProps<"/jugadores/[id]">) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, player: me } = await requireMember();
  const year = new Date().getFullYear();
  const [{ data: p }, { data: fb }, market, { data: wr }] = await Promise.all([
    supabase.from("players").select("id,display_name,positions,avatar_path").eq("id", id).maybeSingle<Pick<Player, "id" | "display_name" | "positions" | "avatar_path">>(),
    supabase.rpc("player_feedback", { p_player: id }),
    marketValues(supabase),
    supabase.rpc("season_wrapped", { p_year: year, p_player: id }),
  ]);
  if (!p) notFound();
  const w = wr as Wrapped | null;
  const r = w?.reports;
  const stats: [string, string | number][] = w ? [
    ["Partidos jugados", w.played], ["Partidos valorados", w.rated], ["Nota media", n1(w.avg_score)],
    ["Puesto en medias", w.rank ? `${w.rank}º de ${w.ranked}` : "—"],
    ["MVP", w.awards.mvp], ["Dandy", w.awards.dandy], ["ÑVP", w.awards.vaya_dia],
    ["Mejor partido", w.best ? `${n1(w.best.score)} (${w.best.opponent})` : "—"],
    ["Peor partido", w.worst ? `${n1(w.worst.score)} (${w.worst.opponent})` : "—"],
    ...(r ? ([
      ["Goles", r.goals], ["Asistencias", r.assists_given], ["Amarillas", r.yellows], ["Rojas", r.reds],
      ["Penaltis marcados", r.pen_scored], ["Penaltis fallados", r.pen_missed],
    ] as [string, number][]) : []),
  ] : [];
  const urls = await signAvatars(supabase, [p.avatar_path]);
  return (
    <>
      <header className="flex items-center gap-3">
        <Avatar url={urls[p.avatar_path ?? ""]} name={p.display_name} size={64} />
        <div className="min-w-0">
          <h1 className="flex items-center"><span className="truncate">{p.display_name}</span><FormArrow avg={market[p.id]?.form_avg} /></h1>
          {!!p.positions.length && <p className="text-sm text-muted">{positionsText(p.positions)}</p>}
          {market[p.id] && (
            <p className="mt-1 flex items-center gap-1.5 text-sm"><StatusIcon status={market[p.id].status} size={20} /><span className="truncate">{market[p.id].status}</span></p>
          )}
        </div>
      </header>
      <MarketCard supabase={supabase} playerId={p.id} mv={market[p.id]} />
      {!!w && (
        <section className="card flex flex-col gap-2">
          <h2>Estadísticas {year}</h2>
          <dl className="grid grid-cols-2 gap-x-4 text-sm">
            {stats.map(([k, v]) => (
              <div key={k} className="flex min-w-0 items-baseline justify-between gap-2 border-b border-line py-1.5">
                <dt className="shrink-0 text-muted">{k}</dt>
                <dd className="min-w-0 text-right font-mono font-semibold [overflow-wrap:anywhere]">{v}</dd>
              </div>
            ))}
          </dl>
        </section>
      )}
      <PlayerFeedback data={fb as Feedback | null} self={p.id === me.id} name={p.display_name} />
    </>
  );
}
