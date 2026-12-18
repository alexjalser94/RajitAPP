import Link from "next/link";
import { after } from "next/server";
import { requireMember } from "@/lib/session";
import { MATCH_COLS, ResultChip, VOTING_STATUS_LABEL, fmtDate, fmtTime, seasonSummary, todayMadrid, votingStatus, type Match } from "@/lib/matches";
import { syncCalendar } from "@/lib/sync-calendar";
import { TeamCrest } from "../../ui";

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
  const { data } = await supabase.from("matches").select(MATCH_COLS).order("played_on").order("kickoff");
  const allMatches = (data ?? []) as Match[];
  const dateKey = (m: Match) => `${m.played_on} ${m.kickoff ?? ""}`;
  const byRecent = (a: Match, b: Match) => dateKey(b).localeCompare(dateKey(a));
  const matches = allMatches;
  const upcoming = allMatches.filter((m) => !m.finished).sort((a, b) => dateKey(a).localeCompare(dateKey(b)));
  const played = allMatches.filter((m) => m.finished).sort(byRecent);
  lazyResultSync(matches);
  const s = seasonSummary(matches);
  // Ids con resumen disponible (publicado, terminado y votación cerrada con umbral), sin conteos.
  const { data: withSummary } = await supabase.rpc("matches_with_summary");
  const hasSummary = new Set((withSummary ?? []) as string[]);

  return (
    <>
      <div className="flex items-center justify-between gap-3">
        <h1>Partidos</h1>
        <a
          href="/api/calendario"
          download
          className="inline-flex min-h-10 shrink-0 items-center gap-1.5 rounded-full border border-line px-3 text-sm font-semibold text-muted transition-colors hover:text-ink focus-visible:outline-2"
        >
          <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" width={18} height={18}>
            <rect x="3" y="5" width="18" height="16" rx="2" />
            <path d="M16 3v4M8 3v4M3 10h18M12 14v4M10 16h4" />
          </svg>
          Calendario
        </a>
      </div>
      {!matches.length && <p className="text-muted">Aún no hay partidos.</p>}
      {s.pj > 0 && (
        <section className="card">
          <h2 className="mb-2 font-semibold">Temporada</h2>
          <div className="grid grid-cols-6 gap-1 text-center text-xs min-[380px]:text-sm">
            {([["PJ", s.pj], ["G", s.g], ["E", s.e], ["P", s.p], ["GF", s.gf], ["GC", s.gc]] as const).map(([k, v]) => (
              <div key={k}><p className="text-muted">{k}</p><p className="font-mono text-lg font-bold">{v}</p></div>
            ))}
          </div>
        </section>
      )}
      {[["Próximos", upcoming], ["Jugados", played]].map(([title, list]) =>
        (list as Match[]).length ? (
          <section key={title as string} className="flex flex-col gap-3">
            <h2 className="flex items-baseline gap-2 text-sm font-semibold uppercase tracking-wide text-muted">
              {title as string} <span className="font-mono text-xs">{(list as Match[]).length}</span>
            </h2>
            <ul className="flex flex-col gap-3">
              {(list as Match[]).map((m) => (
              <li key={m.id} className="card flex flex-col">
                <Link href={`/partidos/${m.id}`} className="flex min-h-11 items-center gap-3">
                  <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl border border-line bg-sunken p-1 [&_img]:rounded-none">
                    <TeamCrest name={m.opponent} size={40} />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block text-xs text-muted">
                      {m.jornada ? `J${m.jornada} · ` : ""}{m.is_home ? "Local" : "Visitante"}
                    </span>
                    <span className="mt-1 block break-words font-semibold leading-tight">{m.opponent}</span>
                    <span className="mt-1 block text-xs text-muted">
                      {fmtDate(m.played_on)}{m.kickoff && <> · <strong className="text-lg font-extrabold text-ink">{fmtTime(m.kickoff)}</strong></>}
                      {m.published && m.finished ? ` · ${VOTING_STATUS_LABEL[votingStatus(m)].toLowerCase()}` : ""}
                    </span>
                    {player.is_admin && !m.published && <span className="ml-0 block text-xs text-accent">Sin publicar</span>}
                  </span>
                  <span className="shrink-0 whitespace-nowrap"><ResultChip m={m} /></span>
                </Link>
                {hasSummary.has(m.id) && (
                  <div className="mt-3 flex items-stretch border-t border-line pt-3 text-sm font-semibold text-accent">
                  <Link
                    href={`/partidos/${m.id}/resumen`}
                    className="flex min-h-11 min-w-0 flex-1 items-center gap-2"
                  >
                    <svg aria-hidden viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" width={20} height={20}>
                      <rect x="5" y="4" width="14" height="17" rx="2" />
                      <path d="M9 4V3h6v1" />
                      <path d="m12 9 1.2 2.4 2.6.4-1.9 1.8.5 2.6-2.4-1.3-2.4 1.3.5-2.6-1.9-1.8 2.6-.4z" />
                    </svg>
                    <span className="flex-1">Resumen del partido</span>
                    <span aria-hidden className="text-lg leading-none">›</span>
                  </Link>
                  <Link
                    href={`/partidos/${m.id}/wrapped`}
                    className="ml-3 flex min-h-11 shrink-0 items-center gap-1 border-l border-line pl-3"
                  >
                    <span aria-hidden>✨</span> Wrapped
                  </Link>
                  </div>
                )}
              </li>
                  ))}
            </ul>
          </section>
        ) : null,
      )}
    </>
  );
}
