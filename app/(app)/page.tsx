import Link from "next/link";
import { requireMember } from "@/lib/session";
import { MATCH_COLS, ResultChip, fmtDate, fmtTime, monthKey, pendingVotes, todayMadrid, type Match } from "@/lib/matches";
import { getStandings } from "@/lib/league";
import { TeamCrest } from "../ui";

export default async function Home() {
  const { supabase, player } = await requireMember();
  // Sin filtro published: la RLS limita a miembros a lo publicado; el admin ve todo.
  const [pending, { data }, standings] = await Promise.all([
    pendingVotes(supabase, player.id),
    supabase.from("matches").select(MATCH_COLS).order("played_on").order("kickoff"),
    getStandings(),
  ]);
  const all = (data ?? []) as Match[];
  const today = todayMadrid();
  const next = all.find((m) => !m.finished && m.played_on >= today);
  const last = [...all].reverse().find((m) => m.finished);
  const us = standings?.find((r) => r.isUs);

  return (
    <>
      <h1>Hola, {player.display_name}</h1>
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
      {next && (
        <Link href={`/partidos/${next.id}`} className="card block">
          <p className="text-sm text-muted">Próximo partido{next.jornada ? ` · Jornada ${next.jornada}` : ""}</p>
          <p className="mt-1 inline-flex items-center gap-2 text-lg font-semibold">{next.is_home ? "Local" : "Visitante"} vs <TeamCrest name={next.opponent} size={28} />{next.opponent}</p>
          <p className="text-sm text-muted">
            {fmtDate(next.played_on)}{next.kickoff && <> · <strong className="text-2xl font-extrabold text-ink">{fmtTime(next.kickoff)}</strong></>}{next.venue ? ` · ${next.venue}` : ""}
          </p>
        </Link>
      )}
      {last ? (
        <Link href={`/partidos/${last.id}`} className="card block">
          <p className="text-sm text-muted">Último resultado · {fmtDate(last.played_on)}</p>
          <div className="mt-1 flex items-center justify-between">
            <span className="inline-flex items-center gap-2 text-lg font-semibold">vs <TeamCrest name={last.opponent} size={28} />{last.opponent}</span>
            <ResultChip m={last} />
          </div>
        </Link>
      ) : (
        !next && <p className="card text-muted">Aún no hay partidos.</p>
      )}
      {us && (
        <Link href="/liga" className="card block">
          <p className="text-sm text-muted">Clasificación de la liga</p>
          <p className="mt-1 font-semibold">
            {us.pos}º · {us.pts} pts <span className="text-sm font-normal text-muted">({us.pj} PJ · {us.g}G {us.e}E {us.p}P)</span>
          </p>
        </Link>
      )}

      <div className="grid grid-cols-3 gap-2 text-center text-sm">
        <Link href="/clasificacion" className="btn-ghost">Ranking</Link>
        <Link href={`/mes/${monthKey()}`} className="btn-ghost">Mes</Link>
      </div>
    </>
  );
}
