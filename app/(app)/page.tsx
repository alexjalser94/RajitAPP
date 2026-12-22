import Link from "next/link";
import { Suspense } from "react";
import { requireMember } from "@/lib/session";
import { lazyResultSync } from "@/lib/lazy-sync";
import { MATCH_COLS, ResultChip, fmtDate, fmtTime, pendingReports, pendingVotes, todayMadrid, type Match } from "@/lib/matches";
import type { MatchChallenges } from "@/lib/challenges";
import { formLevel, trendLabel, type PlayerForm } from "@/lib/form";
import { FormBadge } from "@/lib/form-ui";
import { TeamCrest } from "../ui";
import { MatchWeather } from "./match-weather";
import { InstallButton } from "./install-button";
import { StandingsChip, StandingsChipSkeleton } from "./standings-chip";
import { ProfileTicker, ProfileTickerSkeleton } from "./profile-ticker";

export default async function Home() {
  const { supabase, player } = await requireMember();
  // Sin filtro published: la RLS limita a miembros a lo publicado; el admin ve todo.
  const [pending, reports, { data }, { data: pf }] = await Promise.all([
    pendingVotes(supabase, player.id),
    pendingReports(supabase, player.id),
    supabase.from("matches").select(MATCH_COLS).order("played_on").order("kickoff"),
    supabase.rpc("player_form", { p_player: player.id }),
  ]);
  const myForm = ((pf ?? []) as PlayerForm[])[0] ?? null;
  const all = (data ?? []) as Match[];
  lazyResultSync(all);
  const today = todayMadrid();
  const next = all.find((m) => !m.finished && !m.cancelled && m.played_on >= today);
  // Retos recibidos pendientes de los próximos partidos (0090): solo el remitente y el enlace.
  const incoming = (await Promise.all(all.filter((m) => !m.finished && !m.cancelled && m.published && m.played_on >= today).map(async (m) => {
    const { data: c } = await supabase.rpc("match_challenges", { p_match: m.id });
    return ((c as MatchChallenges | null)?.pending ?? []).filter((x) => x.incoming && x.status === "pending").map((x) => ({ ...x, match: m }));
  }))).flat();
  const last = [...all].reverse().find((m) => m.finished);

  return (
    <>
      <h1 className="sr-only">Inicio</h1>
      <div className="flex flex-wrap items-center gap-2">
        <Suspense fallback={<StandingsChipSkeleton />}>
          <StandingsChip />
        </Suspense>
        <Suspense fallback={<ProfileTickerSkeleton />}>
          <ProfileTicker supabase={supabase} playerId={player.id} />
        </Suspense>
      </div>
      {pending.map((m) => (
        <Link key={m.id} href={`/partidos/${m.id}/votar`} className="card block border-line-strong">
          <p className="text-sm text-accent">Pendiente de votar</p>
          <p className="text-lg font-semibold">vs {m.opponent}</p>
          <p className="text-sm text-muted">
            {fmtDate(m.played_on)} · cierra {new Date(m.voting_closes_at).toLocaleString("es-ES", { timeZone: "Europe/Madrid" })}
          </p>
          <span className="btn mt-3 w-full">Votar</span>
        </Link>
      ))}
      {reports.map((m) => (
        <Link key={m.id} href={`/partidos/${m.id}#informe`} className="card block border-line-strong">
          <p className="text-sm text-accent">Pendiente de informe personal</p>
          <p className="text-lg font-semibold">vs {m.opponent}</p>
          <p className="text-sm text-muted">{fmtDate(m.played_on)} · goles y tarjetas</p>
          <span className="btn mt-3 w-full">Rellenar informe personal</span>
        </Link>
      ))}
      {next && (
        <Link href={`/partidos/${next.id}`} className="card block">
          <p className="text-sm text-muted">Próximo partido{next.jornada ? ` · Jornada ${next.jornada}` : ""}</p>
          <p className="mt-1 flex flex-wrap items-center gap-x-2 break-words text-lg font-semibold">{next.is_home ? "Local" : "Visitante"} vs <TeamCrest name={next.opponent} size={28} />{next.opponent}</p>
          <p className="text-sm text-muted">
            {fmtDate(next.played_on)}{next.kickoff && <> · <strong className="text-2xl font-extrabold text-ink">{fmtTime(next.kickoff)}</strong></>}{next.venue ? ` · ${next.venue}` : ""}
          </p>
          <Suspense fallback={null}><MatchWeather playedOn={next.played_on} kickoff={next.kickoff} /></Suspense>
        </Link>
      )}
      {myForm && (
        <Link href={`/jugadores/${player.id}`} className="card flex items-center justify-between gap-3" data-testid="forma-home">
          <span className="min-w-0">
            <span className="block text-sm text-muted">Tu forma</span>
            <span className="block font-semibold">{myForm.form == null ? "En evaluación" : `${formLevel(myForm.form)}${myForm.rusty ? " · oxidado" : ""}`}</span>
            {myForm.form != null && <span className="text-xs text-muted">Tendencia: {trendLabel(myForm.trend) ?? "sin datos"}</span>}
          </span>
          <FormBadge f={myForm} />
        </Link>
      )}
      {incoming.map((c) => (
        <Link key={c.id} href={`/partidos/${c.match.id}#retos`} className="card block border-brand">
          <p className="font-semibold">⚔️ {c.sender_name} te ha retado</p>
          <p className="text-sm text-muted">vs {c.match.opponent} · acepta o rechaza antes de que empiece.</p>
        </Link>
      ))}
      {last ? (
        <Link href={`/partidos/${last.id}`} className="card block">
          <p className="text-sm text-muted">Último resultado · {fmtDate(last.played_on)}</p>
          <div className="mt-1 flex items-center justify-between gap-2">
            <span className="flex min-w-0 items-center gap-2 break-words text-lg font-semibold">vs <TeamCrest name={last.opponent} size={28} />{last.opponent}</span>
            <ResultChip m={last} />
          </div>
        </Link>
      ) : (
        !next && <p className="card text-muted">Aún no hay partidos.</p>
      )}
      <InstallButton />
    </>
  );
}
