import Link from "next/link";
import { after } from "next/server";
import { requireMember } from "@/lib/session";
import { MATCH_COLS, ResultChip, fmtDate, fmtTime, isOpen, seasonSummary, todayMadrid, type Match } from "@/lib/matches";
import { getStandings } from "@/lib/league";
import { syncCalendar } from "@/lib/sync-calendar";
import { Standings } from "./standings";
import { MatchTabs } from "./match-tabs";

let lastLazy = 0; // por instancia: evita machacar la web si se abre /partidos muchas veces

// Domingo con partido hoy sin finalizar y >=2h desde su hora de inicio: refresco en segundo plano.
function lazyResultSync(matches: Match[]) {
  const now = new Date();
  const tz = { timeZone: "Europe/Madrid" } as const;
  if (now.toLocaleDateString("en-US", { ...tz, weekday: "short" }) !== "Sun" || Date.now() - lastLazy < 600_000) return;
  const [h, mi] = now.toLocaleTimeString("en-GB", { ...tz, hour12: false }).split(":").map(Number);
  const today = todayMadrid();
  const due = matches.some((m) => {
    if (m.played_on !== today || m.finished || !m.kickoff) return false;
    const [kh, km] = m.kickoff.split(":").map(Number);
    return h * 60 + mi >= kh * 60 + km + 120;
  });
  if (!due) return;
  lastLazy = Date.now();
  after(async () => {
    const r = await syncCalendar({ today: true });
    if (!r.ok) console.error(`[partidos] refresco perezoso: ${r.error}`);
  });
}

export default async function PartidosPage() {
  const { supabase, player } = await requireMember();
  // Sin filtro published: la RLS ya limita a miembros a lo publicado y el admin ve todo.
  const [{ data }, standings] = await Promise.all([
    supabase.from("matches").select(MATCH_COLS).order("played_on").order("kickoff"),
    getStandings(),
  ]);
  const allMatches = (data ?? []) as Match[];
  const dateKey = (m: Match) => `${m.played_on} ${m.kickoff ?? ""}`;
  const byRecent = (a: Match, b: Match) => dateKey(b).localeCompare(dateKey(a));
  const latestPlayed = allMatches.filter((m) => m.finished).sort(byRecent)[0];
  const nextUnplayed = allMatches.filter((m) => !m.finished).sort((a, b) => dateKey(a).localeCompare(dateKey(b)))[0];
  const featuredIds = new Set([latestPlayed?.id, nextUnplayed?.id]);
  const matches = [
    ...(latestPlayed ? [latestPlayed] : []),
    ...(nextUnplayed ? [nextUnplayed] : []),
    ...allMatches.filter((m) => !featuredIds.has(m.id)).sort(byRecent),
  ];
  lazyResultSync(matches);
  const s = seasonSummary(matches);

  return (
    <>
      <h1>Partidos</h1>
      {!matches.length && <p className="text-muted">Aún no hay partidos.</p>}
      <MatchTabs
        matches={
          <>
            {s.pj > 0 && (
              <section className="card">
                <h2 className="mb-2 font-semibold">Temporada</h2>
                <div className="grid grid-cols-6 gap-1 text-center text-sm">
            {([["PJ", s.pj], ["G", s.g], ["E", s.e], ["P", s.p], ["GF", s.gf], ["GC", s.gc]] as const).map(([k, v]) => (
              <div key={k}><p className="text-muted">{k}</p><p className="font-mono text-lg font-bold">{v}</p></div>
            ))}
                </div>
              </section>
            )}
            <ul className="flex flex-col gap-3">
              {matches.map((m) => (
                <li key={m.id}>
            <Link href={`/partidos/${m.id}`} className="card flex min-h-11 items-center justify-between gap-2">
              <span className="min-w-0">
                <span className="block font-semibold">
                  {m.jornada ? `J${m.jornada} · ` : ""}{m.is_home ? "Local" : "Visitante"} vs {m.opponent}
                </span>
                <span className="text-sm text-muted">
                  {fmtDate(m.played_on)}{m.kickoff ? ` · ${fmtTime(m.kickoff)}` : ""}
                  {m.published && m.finished ? ` · ${isOpen(m) ? "votación abierta" : "cerrado"}` : ""}
                </span>
                {player.is_admin && !m.published && <span className="ml-0 block text-xs text-accent">Sin publicar</span>}
              </span>
              <span className="shrink-0 whitespace-nowrap"><ResultChip m={m} /></span>
            </Link>
                </li>
              ))}
            </ul>
          </>
        }
        standings={<Standings rows={standings} />}
      />
    </>
  );
}
