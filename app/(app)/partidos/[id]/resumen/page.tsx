import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { AWARDS, Score, fmtDate } from "@/lib/matches";
import { Delta, fmtEur } from "@/lib/market";
import { Avatar, ShareButton } from "../../../../ui";

type Ref = { player_id: string; name: string };
type Row = {
  player_id: string;
  name: string;
  avatar_path: string | null;
  avg_score: number | null;
  n: number | null;
  badges: { key: string; label: string; emoji: string; n: number }[];
  goals: number;
  assists: number;
  yellow_cards: number;
  red_card: boolean;
  market: { value_after: number; delta: number } | null;
};
type Wrapped = {
  match: { jornada: number | null; played_on: string; opponent: string; goals_for: number; goals_against: number };
  awards: Record<keyof typeof AWARDS, Ref[]>;
  players: Row[];
};

const scoreColor = (s: number) => (s >= 7 ? "text-success" : s < 5 ? "text-danger" : "text-ink");
const fmtScore = (s: number) => Number(s).toFixed(2);

export default async function ResumenPage({ params }: PageProps<"/partidos/[id]/resumen">) {
  const { id } = await params;
  const { supabase } = await requireMember();
  const { data } = await supabase.rpc("match_wrapped", { p_match: id });
  const w = data as Wrapped | null;
  if (!w) notFound();
  const { match: m, awards, players } = w;
  const urls = await signAvatars(supabase, players.map((p) => p.avatar_path));
  const avatarOf = Object.fromEntries(players.map((p) => [p.player_id, urls[p.avatar_path ?? ""]]));
  const best = players[0]?.avg_score != null ? players[0] : null;

  const lines = [
    `RajitAPP · ${m.jornada ? `J${m.jornada} · ` : ""}vs ${m.opponent} ${m.goals_for}-${m.goals_against}`,
    ...(["mvp", "dandy", "vaya_dia"] as const).filter((k) => awards[k].length).map((k) => `${AWARDS[k]}: ${awards[k].map((a) => a.name).join(", ")}`),
    best && `⭐ Mejor media: ${best.name} ${fmtScore(best.avg_score!)}`,
  ].filter(Boolean) as string[];

  return (
    <>
      <Link href={`/partidos/${id}`} className="inline-flex min-h-11 items-center text-sm text-muted">← Partido</Link>

      <article className="card flex flex-col items-center gap-1 text-center">
        <p className="text-sm text-muted">{m.jornada ? `J${m.jornada} · ` : ""}{fmtDate(m.played_on)}</p>
        <h1 className="text-xl font-bold">vs {m.opponent}</h1>
        <div className="text-3xl"><Score m={m} /></div>
      </article>

      <section className="card flex flex-col gap-3">
        <h2 className="font-semibold">Premios</h2>
        {(["mvp", "dandy", "vaya_dia"] as const).map((k) => (
          <div key={k} className="flex items-center gap-3">
            <span className="w-24 shrink-0 text-sm">{AWARDS[k]}</span>
            {awards[k].length ? (
              <span className="flex min-w-0 flex-wrap gap-2">
                {awards[k].map((a) => (
                  <span key={a.player_id} className="flex items-center gap-2">
                    <Avatar url={avatarOf[a.player_id]} name={a.name} size={32} />
                    <span className="font-semibold">{a.name}</span>
                  </span>
                ))}
              </span>
            ) : <span className="text-sm text-muted">Desierto</span>}
          </div>
        ))}
      </section>

      <section className="flex flex-col gap-3">
        <h2 className="text-sm font-semibold uppercase tracking-wide text-muted">Jugadores</h2>
        <ul className="flex flex-col gap-3">
          {players.map((p) => (
            <li key={p.player_id} className="card flex flex-col gap-2">
              <div className="flex items-center gap-3">
                <Avatar url={avatarOf[p.player_id]} name={p.name} size={40} />
                <span className="min-w-0 flex-1">
                  <span className="block break-words font-semibold leading-tight">{p.name}</span>
                  <span className="text-sm">
                    {"⚽".repeat(p.goals)}{"🅰️".repeat(p.assists)}{"🟨".repeat(p.yellow_cards)}{p.red_card && "🟥"}
                  </span>
                </span>
                <span className="shrink-0 text-right">
                  {p.avg_score != null
                    ? <span className={`block font-mono text-2xl font-extrabold ${scoreColor(p.avg_score)}`}>{fmtScore(p.avg_score)}</span>
                    : <span className="block text-xs text-muted">Sin nota</span>}
                </span>
              </div>
              {p.badges.length > 0 && (
                <p className="flex flex-wrap gap-2 text-sm">
                  {p.badges.map((b) => (
                    <span key={b.key} title={b.label} className="rounded-full bg-sunken px-2 py-0.5">{b.emoji} ×{b.n}</span>
                  ))}
                </p>
              )}
              {p.market && (
                <p className="flex items-center gap-2 text-sm">
                  <span className="text-muted">Valor:</span>
                  <span className="font-mono font-semibold">{fmtEur(p.market.value_after)}</span>
                  <Delta d={p.market.delta} />
                </p>
              )}
            </li>
          ))}
        </ul>
      </section>

      <ShareButton title={`vs ${m.opponent}`} text={lines.join("\n")} />
    </>
  );
}
