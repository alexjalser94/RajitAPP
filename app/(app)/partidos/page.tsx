import Link from "next/link";
import { requireMember } from "@/lib/session";
import { MATCH_COLS, ResultChip, VOTING_STATUS_LABEL, fmtDate, fmtTime, seasonSummary, votingStatus, type Match } from "@/lib/matches";
import { lazyResultSync } from "@/lib/lazy-sync";
import { lazyNotify } from "@/lib/push";
import { Suspense } from "react";
import { TeamCrest } from "../../ui";
import { MatchWeather } from "../match-weather";
import { DownloadCalendar } from "./download-calendar";
import Loading from "../loading";

// La cabecera es estática (se precarga con el enlace); la lista llega después.
export default function PartidosPage() {
  return (
    <>
      <div className="flex items-center justify-between gap-3">
        <h1>Partidos</h1>
        <DownloadCalendar />
      </div>
      <Suspense fallback={<Loading />}>
        <Lista />
      </Suspense>
    </>
  );
}

async function Lista() {
  const { supabase, player } = await requireMember();
  const [{ data }, { data: withSummary }] = await Promise.all([
    // Sin filtro published: la RLS ya limita a miembros a lo publicado y el admin ve todo.
    supabase.from("matches").select(MATCH_COLS).order("played_on").order("kickoff"),
    // Ids con resumen disponible (final, o en vivo con >= 3 votos si ya voté: 0069), sin conteos.
    supabase.rpc("matches_with_summary"),
  ]);
  const allMatches = (data ?? []) as Match[];
  const dateKey = (m: Match) => `${m.played_on} ${m.kickoff ?? ""}`;
  const byRecent = (a: Match, b: Match) => dateKey(b).localeCompare(dateKey(a));
  const matches = allMatches;
  const upcoming = allMatches.filter((m) => !m.finished).sort((a, b) => dateKey(a).localeCompare(dateKey(b)));
  const played = allMatches.filter((m) => m.finished).sort(byRecent);
  lazyResultSync(matches);
  lazyNotify();
  const s = seasonSummary(matches);
  const hasSummary = new Set((withSummary ?? []) as string[]);

  return (
    <>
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
                    {m.cancelled && <span className="ml-0 text-xs font-semibold text-danger">Cancelado</span>}
                    {!m.finished && !m.cancelled && <Suspense fallback={null}><MatchWeather playedOn={m.played_on} kickoff={m.kickoff} /></Suspense>}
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
