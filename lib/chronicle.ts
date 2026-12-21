// Crónica del partido para compartir por WhatsApp. Módulo puro (sin DOM ni dependencias de la app):
// solo usa datos que ya ve cualquier miembro en el resumen (`match_wrapped`).

type Ref = { name: string };
type Row = {
  name: string;
  avg_score: number | null;
  badges: { label: string; emoji: string; n: number }[];
  goals: number;
  assists: number;
  yellow_cards: number;
  red_card: boolean;
  market: { delta: number } | null;
};
export type ChronicleInput = {
  match: { jornada: number | null; opponent: string; goals_for: number; goals_against: number };
  awards: { mvp: Ref[]; dandy: Ref[]; vaya_dia: Ref[] };
  players: Row[];
};

const eur = (n: number) => `${Math.abs(n).toLocaleString("es-ES", { minimumFractionDigits: 2, maximumFractionDigits: 2 })} €`;
const nota = (n: number) => n.toLocaleString("es-ES", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const names = (rows: Ref[]) => rows.map((r) => r.name).join(", ");
const withN = (p: Row, n: number) => (n > 1 ? `${p.name} (${n})` : p.name);

/** Titular según el resultado; varía de forma estable con la jornada para no repetir frase. */
function headline({ jornada, opponent: o, goals_for: f, goals_against: c }: ChronicleInput["match"]) {
  const d = f - c;
  const pick = (opts: string[]) => opts[(jornada ?? 0) % opts.length];
  if (d >= 4) return pick([`🔥 Goleada de las nuestras ante ${o}.`, `🔥 Paseo ante ${o}: no hubo color.`]);
  if (d >= 2) return pick([`💪 Victoria cómoda ante ${o}.`, `💪 Tres puntos sin sufrir ante ${o}.`]);
  if (d === 1) return pick([`😅 Victoria por la mínima ante ${o}.`, `😅 Ganamos a ${o} sufriendo hasta el final.`]);
  if (d === 0) return pick([`🤝 Reparto de puntos con ${o}.`, `🤝 Empate con ${o}: ni para ti ni para mí.`]);
  if (d === -1) return pick([`💔 Derrota por la mínima ante ${o}.`, `💔 Se nos escapó por un gol ante ${o}.`]);
  if (d > -6) return pick([`😕 Derrota ante ${o}.`, `😕 Tarde torcida ante ${o}.`]);
  return `🧥🚌 Tarde de capucha y al bus: ${o} nos pasó por encima.`;
}

export function buildChronicle(w: ChronicleInput, date: string): string {
  const { match: m, awards, players } = w;
  const sign = m.goals_for > m.goals_against ? "✅" : m.goals_for < m.goals_against ? "❌" : "🤝";
  const scored = players.filter((p) => p.avg_score != null).sort((a, b) => b.avg_score! - a.avg_score!);
  const best = scored[0];
  const worst = scored.length > 1 ? scored[scored.length - 1] : undefined;
  const scoreOf = (n: string) => scored.find((p) => p.name === n)?.avg_score;
  const award = (emoji: string, label: string, rows: Ref[]) =>
    rows.length ? `${emoji} *${label}:* ${rows.map((r) => (scoreOf(r.name) != null ? `${r.name} (${nota(scoreOf(r.name)!)})` : r.name)).join(", ")}` : null;

  // Chapa más repartida del partido (suma de todos los jugadores).
  const totals = new Map<string, { emoji: string; label: string; n: number }>();
  for (const p of players) for (const b of p.badges) {
    const t = totals.get(b.label) ?? { emoji: b.emoji, label: b.label, n: 0 };
    t.n += b.n;
    totals.set(b.label, t);
  }
  const topBadge = [...totals.values()].sort((a, b) => b.n - a.n)[0];

  const goals = players.filter((p) => p.goals > 0).sort((a, b) => b.goals - a.goals);
  const assists = players.filter((p) => p.assists > 0).sort((a, b) => b.assists - a.assists);
  const reds = players.filter((p) => p.red_card);
  const yellows = players.filter((p) => p.yellow_cards > 0 && !p.red_card);
  const mk = players.filter((p) => p.market);
  const up = mk.reduce<Row | null>((r, p) => (p.market!.delta > 0 && (!r || p.market!.delta > r.market!.delta) ? p : r), null);
  const down = mk.reduce<Row | null>((r, p) => (p.market!.delta < 0 && (!r || p.market!.delta < r.market!.delta) ? p : r), null);

  const sections = [
    [`⚽ *${m.jornada ? `J${m.jornada} · ` : ""}RajitAPP ${m.goals_for} – ${m.goals_against} ${m.opponent}* ${sign}`, date, "", headline(m)],
    [
      goals.length ? `⚽ *Goles:* ${goals.map((p) => withN(p, p.goals)).join(", ")}` : null,
      assists.length ? `🅰️ *Asistencias:* ${assists.map((p) => withN(p, p.assists)).join(", ")}` : null,
      reds.length ? `🟥 *Roja:* ${names(reds)}` : null,
      yellows.length ? `🟨 *Amarillas:* ${names(yellows)}` : null,
    ],
    [award("🏆", "MVP", awards.mvp), award("🎩", "Dandy", awards.dandy), award("🗑️", "ÑVP", awards.vaya_dia)],
    [
      best ? `📈 *Mejor nota:* ${best.name} (${nota(best.avg_score!)})` : null,
      worst ? `📉 *Peor nota:* ${worst.name} (${nota(worst.avg_score!)})` : null,
      topBadge && topBadge.n > 1 ? `${topBadge.emoji} *Chapa más repartida:* ${topBadge.label} ×${topBadge.n}` : null,
    ],
    [
      up ? `💶 *Más sube:* ${up.name} +${eur(up.market!.delta)}` : null,
      down ? `💶 *Más baja:* ${down.name} −${eur(down.market!.delta)}` : null,
    ],
    ["Resumen completo en RajitAPP 👇"],
  ];
  return sections.map((s) => s.filter((l) => l !== null).join("\n")).filter(Boolean).join("\n\n");
}
