import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember, signAvatars } from "@/lib/session";
import { AWARDS, Score, fmtDate } from "@/lib/matches";
import { Delta, fmtEur } from "@/lib/market";
import { Avatar, ShareButton } from "../../../../ui";
import { PlayerBadges, type InfoChip } from "./info-chip";
import { dataSignature } from "@/lib/live-signature";
import { LivePoll } from "../../../live-poll";
import { myOpenVotes } from "@/lib/live-votes";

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
  yellow_talk?: boolean | null; // si la RPC no lo envía, solo "Amarilla"
  market: { value_after: number; delta: number } | null;
};
type Wrapped = {
  live?: boolean;
  match: { jornada: number | null; played_on: string; opponent: string; goals_for: number; goals_against: number };
  awards: Record<keyof typeof AWARDS, Ref[]>;
  players: Row[];
};

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

function chipsOf(p: Row): InfoChip[] {
  const out: InfoChip[] = [];
  if (p.goals > 0) out.push({ key: "g", label: `⚽${p.goals > 1 ? `×${p.goals}` : ""}`, text: `⚽ ${plural(p.goals, "gol", "goles")}` });
  if (p.assists > 0) out.push({ key: "a", label: `🅰️${p.assists > 1 ? `×${p.assists}` : ""}`, text: `🅰️ ${plural(p.assists, "asistencia", "asistencias")}` });
  if (p.yellow_cards > 0) {
    const why = p.yellow_talk ? " por hablar" : p.yellow_talk === false ? " por patada u otro" : "";
    out.push({ key: "y", label: `🟨${p.yellow_cards > 1 ? `×${p.yellow_cards}` : ""}`, text: `🟨 ${p.yellow_cards > 1 ? `${p.yellow_cards} amarillas` : "Amarilla"}${why}` });
  }
  if (p.red_card) out.push({ key: "r", label: "🟥", text: "🟥 Roja" });
  for (const b of p.badges) out.push({ key: `b-${b.key}`, label: `${b.emoji} ×${b.n}`, text: `${b.emoji} ${b.label} · la recibió ×${b.n}` });
  return out;
}

// Podio: Dandy izquierda, MVP centro (más alto), ÑVP derecha.
const PODIUM = [
  { k: "dandy", order: "order-1", avatar: 52, height: "h-16", tone: "border-line-strong bg-sunken" },
  { k: "mvp", order: "order-2", avatar: 64, height: "h-24", tone: "border-warning bg-warning-bg" },
  { k: "vaya_dia", order: "order-3", avatar: 52, height: "h-12", tone: "border-danger bg-danger-bg" },
] as const;

const scoreColor = (s: number) => (s >= 7 ? "text-success" : s < 5 ? "text-danger" : "text-ink");
const fmtScore = (s: number) => Number(s).toFixed(2);

export default async function ResumenPage({ params }: PageProps<"/partidos/[id]/resumen">) {
  const { id } = await params;
  const { supabase, player } = await requireMember();
  const { data } = await supabase.rpc("match_wrapped", { p_match: id });
  const w = data as Wrapped | null;
  if (!w) {
    // Votación abierta: el resumen en directo solo para quien ya votó (y con al menos 3 votos).
    const { voted, pending } = await myOpenVotes(supabase, player.id, id);
    if (!voted.length && !pending.length) notFound();
    return (
      <>
        <Link href={`/partidos/${id}`} className="inline-flex min-h-11 items-center text-sm text-muted">← Partido</Link>
        <p className="card text-sm text-muted">
          {pending.length ? "Vota para ver el resumen en directo." : "El resumen en directo aparece cuando hayan votado al menos 3."}
        </p>
        {pending.length ? <Link href={`/partidos/${id}/votar`} className="btn w-full">Votar</Link>
          : <LivePoll rpc="match_wrapped" args={{ p_match: id }} signature={dataSignature(null)} />}
      </>
    );
  }
  const { match: m, awards, players } = w;
  const urls = await signAvatars(supabase, players.map((p) => p.avatar_path));
  const avatarOf = Object.fromEntries(players.map((p) => [p.player_id, urls[p.avatar_path ?? ""]]));

  const sign = m.goals_for > m.goals_against ? "✅" : m.goals_for < m.goals_against ? "❌" : "🤝";
  const names = (k: keyof typeof AWARDS) => awards[k].map((x) => x.name).join(", ");
  const rated = players.filter((p) => p.avg_score != null).slice(0, 10);
  const mk = players.filter((p) => p.market);
  const up = mk.reduce<Row | null>((r, p) => (p.market!.delta > 0 && (!r || p.market!.delta > r.market!.delta) ? p : r), null);
  const down = mk.reduce<Row | null>((r, p) => (p.market!.delta < 0 && (!r || p.market!.delta < r.market!.delta) ? p : r), null);
  const sc = (n: number) => Number(n).toLocaleString("es-ES", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const lines = [
    `⚽ *${m.jornada ? `J${m.jornada} · ` : ""}vs ${m.opponent}*`,
    `*RajitAPP ${m.goals_for} – ${m.goals_against} ${m.opponent}* ${sign} · ${fmtDate(m.played_on)}`,
    "",
    ...(["mvp", "dandy", "vaya_dia"] as const).filter((k) => awards[k].length).map((k) => `${AWARDS[k].replace(/^(\S+) (.*)$/, "$1 *$2:*")} ${names(k)}`),
    ...(rated.length ? [
      "",
      "📊 *Notas medias*",
      ...rated.map((p, i) => {
        const bs = [...p.badges].sort((x, y) => y.n - x.n).slice(0, 3).map((b) => `${b.emoji}×${b.n}`);
        const st = [p.goals > 0 && `⚽${p.goals}`, p.assists > 0 && `🅰️${p.assists}`, p.yellow_cards > 0 && "🟨", p.red_card && "🟥"].filter(Boolean) as string[];
        const extra = [...bs, ...st].join(" ");
        return `${i + 1}. ${p.name} · ${sc(p.avg_score!)}${extra ? `  ${extra}` : ""}`;
      }),
    ] : []),
    ...(up || down ? [
      "",
      `💶 *Valor de mercado*: ${[up && `▲ mayor subida: ${up.name} +${fmtEur(up.market!.delta)}`, down && `▼ mayor bajada: ${down.name} −${fmtEur(Math.abs(down.market!.delta))}`].filter(Boolean).join(" · ")}`,
    ] : []),
    "",
    "Mira el resumen completo en RajitAPP 👇",
  ];

  return (
    <>
      <Link href={`/partidos/${id}`} className="inline-flex min-h-11 items-center text-sm text-muted">← Partido</Link>

      <article className="card flex flex-col items-center gap-1 text-center">
        <p className="text-sm text-muted">{m.jornada ? `J${m.jornada} · ` : ""}{fmtDate(m.played_on)}</p>
        <h1 className="text-xl font-bold">vs {m.opponent}</h1>
        <div className="text-3xl"><Score m={m} /></div>
      </article>
      {w.live && <LivePoll rpc="match_wrapped" args={{ p_match: id }} signature={dataSignature(data)} />}

      <section className="card flex flex-col gap-3" aria-label="Premios del partido">
        <h2 className="font-semibold">Premios</h2>
        <div className="grid grid-cols-3 items-end gap-2">
          {PODIUM.map(({ k, order, avatar, height, tone }) => (
            <div key={k} role="group" aria-label={AWARDS[k]} className={`flex min-w-0 flex-col items-center gap-1 ${order}`}>
              {k === "mvp" && <span aria-hidden className="text-2xl leading-none">🏆</span>}
              {awards[k].map((a) => (
                <Link key={a.player_id} href={`/jugadores/${a.player_id}`} className="flex w-full min-w-0 flex-col items-center gap-1">
                  <Avatar url={avatarOf[a.player_id]} name={a.name} size={awards[k].length > 1 ? 36 : avatar} />
                  <span className="line-clamp-2 w-full break-words text-center text-xs font-semibold leading-tight">{a.name}</span>
                </Link>
              ))}
              <div className={`flex w-full items-center justify-center rounded-t-lg border px-1 text-center text-xs font-bold ${height} ${tone} ${awards[k].length ? "" : "opacity-50"}`}>
                <span>{AWARDS[k]}{!awards[k].length && <span className="block font-normal text-muted">Desierto</span>}</span>
              </div>
            </div>
          ))}
        </div>
      </section>

      <section className="flex flex-col gap-3">
        <h2 className="text-sm font-semibold uppercase tracking-wide text-muted">Jugadores</h2>
        <ul className="flex flex-col gap-3">
          {players.map((p) => (
            <li key={p.player_id} className="card flex flex-col gap-2">
              <div className="flex items-center gap-3">
                <div className="min-w-0 flex-1">
                  <PlayerBadges chips={chipsOf(p)}>
                    <Link href={`/jugadores/${p.player_id}`} className="flex min-h-11 min-w-0 max-w-full items-center gap-2">
                      <Avatar url={avatarOf[p.player_id]} name={p.name} size={40} />
                      <span className="truncate font-semibold leading-tight">{p.name}</span>
                    </Link>
                  </PlayerBadges>
                </div>
                <span className="shrink-0 text-right">
                  {p.avg_score != null
                    ? <span className={`block font-mono text-2xl font-extrabold ${scoreColor(p.avg_score)}`}>{fmtScore(p.avg_score)}</span>
                    : <span className="block text-xs text-muted">Sin nota</span>}
                </span>
              </div>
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

      <ShareButton title={`vs ${m.opponent}`} text={lines.join("\n")} copiedMessage="Resumen copiado, pégalo en WhatsApp" />
    </>
  );
}
