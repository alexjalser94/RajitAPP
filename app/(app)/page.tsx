import Link from "next/link";
import { Suspense } from "react";
import { requireMember } from "@/lib/session";
import { lazyResultSync } from "@/lib/lazy-sync";
import { lazyNotify } from "@/lib/push";
import { MATCH_COLS, ResultChip, fmtDate, fmtTime, fmtVotingTime, pendingWork, todayMadrid, type Match } from "@/lib/matches";
import type { MatchChallenges } from "@/lib/challenges";
import { TEAM_STREAKS, formLevel, teamLevel, trendLabel, type PlayerForm, type TeamForm } from "@/lib/form";
import { FormBadge } from "@/lib/form-ui";
import { editionDate, headline, issueLabel, sectionOf, type Issue, type MyCoachQ, type MyInterview } from "@/lib/press";
import { modalityLabel } from "@/lib/challenges";
import { recordLabel } from "@/lib/records";
import { label as humoLabel } from "@/lib/humometro";
import { MONTH_AWARDS, type MonthAward } from "@/lib/monthly";
import { TeamCrest } from "../ui";
import { XpBar } from "./xp-bar";
import { RecordsPeligro } from "./records/peligro";
import { MatchWeather } from "./match-weather";
import { PushCard } from "./push-card";
import { InstallButton } from "./install-button";
import { StandingsChip, StandingsChipSkeleton } from "./standings-chip";
import { ProfileTicker, ProfileTickerSkeleton } from "./profile-ticker";
import Loading from "./loading";

type Db = Awaited<ReturnType<typeof requireMember>>["supabase"];

// Cada bloque llega cuando está listo: primero lo que hay que hacer y el próximo partido; lo lento (forma, prensa) no retiene el resto.
export default async function Home() {
  const { supabase, player } = await requireMember();
  return (
    <>
      <h1 className="sr-only">Inicio</h1>
      <PushCard />
      <div className="flex flex-wrap items-center gap-2">
        <Suspense fallback={<StandingsChipSkeleton />}>
          <StandingsChip />
        </Suspense>
        <Suspense fallback={<ProfileTickerSkeleton />}>
          <ProfileTicker supabase={supabase} playerId={player.id} />
        </Suspense>
      </div>
      <Suspense fallback={null}>
        <XpBar supabase={supabase} playerId={player.id} link />
      </Suspense>
      <Suspense fallback={<Loading />}>
        <Principal supabase={supabase} playerId={player.id} />
      </Suspense>
    </>
  );
}

async function Principal({ supabase, playerId }: { supabase: Db; playerId: string }) {
  const today = todayMadrid();
  // Sin filtro published: la RLS limita a miembros a lo publicado; el admin ve todo.
  const matches = supabase.from("matches").select(MATCH_COLS).order("played_on").order("kickoff").then(({ data }) => (data ?? []) as Match[]);
  const [{ votes, reports }, all, incoming, { data: ivs }, { data: cqs }, { data: tf }, { data: cc, error: ccError }] = await Promise.all([
    pendingWork(supabase, playerId, matches),
    matches,
    // Retos recibidos pendientes de los próximos partidos (0090): solo el remitente y el enlace.
    // shortcut: solo los 2 primeros; un reto en un partido más lejano se ve en el aviso y en el partido.
    matches.then(async (ms) => (await Promise.all(ms.filter((m) => !m.finished && !m.cancelled && m.published && m.played_on >= today).slice(0, 2).map(async (m) => {
      const { data: c } = await supabase.rpc("match_challenges", { p_match: m.id });
      return ((c as MatchChallenges | null)?.pending ?? []).filter((x) => x.incoming && x.status === "pending").map((x) => ({ ...x, match: m }));
    }))).flat()),
    supabase.rpc("my_press_interviews"),
    supabase.rpc("my_coach_questions"),
    supabase.rpc("team_form"),
    supabase.rpc("my_card_campaign"),
  ]);
  if (ccError) console.error("my_card_campaign:", ccError.message);
  // Valoración de cartas (0112): solo lo que me falta, nunca cuántos han votado.
  const campaign = (cc ?? null) as { closes_at: string; targets: { done: boolean }[] } | null;
  const cardsLeft = campaign?.targets.filter((t) => !t.done).length ?? 0;
  const interviews = [...((ivs ?? []) as MyInterview[]), ...((cqs ?? []) as MyCoachQ[])].filter((i) => i.status === "pending");
  const team = (tf ?? null) as TeamForm | null;
  lazyResultSync(all);
  lazyNotify();
  const next = all.find((m) => !m.finished && !m.cancelled && m.played_on >= today);
  const last = [...all].reverse().find((m) => m.finished);

  return (
    <>
      {votes.map((m) => (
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
      {campaign && cardsLeft > 0 && (
        <Link href="/cartas/valorar" className="card block border-line-strong" data-testid="campana-cartas">
          <p className="text-sm text-accent">Pendiente de valorar cartas</p>
          <p className="text-lg font-semibold">{cardsLeft === 1 ? "Te falta 1 compañero" : `Te faltan ${cardsLeft} compañeros`}</p>
          <p className="text-sm text-muted">Cierra el {fmtVotingTime(campaign.closes_at)}</p>
          <span className="btn mt-3 w-full">Valorar cartas</span>
        </Link>
      )}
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
      <Suspense fallback={<div className="card shimmer h-20" aria-hidden />}>
        <MiForma supabase={supabase} playerId={playerId} />
      </Suspense>
      {team && team.n > 0 && (
        <Link href="/clasificacion" className="card block" data-testid="forma-equipo">
          <span className="flex items-center justify-between gap-3">
            <span className="min-w-0">
              <span className="block text-sm text-muted">Forma del equipo</span>
              <span className="block font-semibold">{team.form == null ? "En evaluación" : `${teamLevel(team.form)} · ${team.form}`}</span>
            </span>
            <span className="flex gap-1 font-mono text-sm font-bold">
              {[...team.last].reverse().map((l) => (
                <span key={l.match_id} title={`${l.gf}-${l.ga}`} className={l.res === "V" ? "text-success" : l.res === "D" ? "text-danger" : "text-muted"}>{l.res}</span>
              ))}
            </span>
          </span>
          {(() => {
            const on = (Object.keys(TEAM_STREAKS) as (keyof typeof TEAM_STREAKS)[]).filter((k) => team.streaks[k].current >= 2);
            return on.length > 0 && <span className="mt-1 block text-xs text-muted">Rachas: {on.map((k) => `${team.streaks[k].current} ${TEAM_STREAKS[k]}`).join(" · ")}</span>;
          })()}
        </Link>
      )}
      {interviews.map((iv) => (
        <Link key={iv.id} href="/prensa" className="card block border-brand" data-testid="entrevista-pendiente">
          <p className="font-semibold">🎙️ La prensa quiere hablar contigo</p>
          <p className="text-sm text-muted">Zona mixta · vs {iv.opponent} · responde o di «sin comentarios».</p>
        </Link>
      ))}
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
      <Suspense fallback={null}>
        <RecordsPeligro />
      </Suspense>
      <Suspense fallback={null}>
        <PremiosMes supabase={supabase} />
      </Suspense>
      <Suspense fallback={null}>
        <UltimaHora supabase={supabase} />
      </Suspense>
      <InstallButton />
    </>
  );
}

async function MiForma({ supabase, playerId }: { supabase: Db; playerId: string }) {
  const { data } = await supabase.rpc("player_form", { p_player: playerId });
  const myForm = ((data ?? []) as PlayerForm[])[0] ?? null;
  if (!myForm) return null;
  return (
    <Link href={`/jugadores/${playerId}`} className="card flex items-center justify-between gap-3" data-testid="forma-home">
      <span className="min-w-0">
        <span className="block text-sm text-muted">Tu forma</span>
        <span className="block font-semibold">{myForm.form == null ? "Sin datos" : formLevel(myForm.form)}</span>
        {myForm.form != null && <span className="text-xs text-muted">{trendLabel(myForm.trend) ? `Tendencia: ${trendLabel(myForm.trend)}` : "Sin tendencia"}</span>}
      </span>
      <FormBadge f={myForm} compact />
    </Link>
  );
}

// Último mes certificado: solo Jugador y Paquete (0140).
async function PremiosMes({ supabase }: { supabase: Db }) {
  const { data, error } = await supabase.rpc("month_winners").limit(1);
  if (error) console.error("month_winners:", error.message);
  const month = ((data ?? []) as { month: string; awards: MonthAward[] }[])[0];
  if (!month?.awards.length) return null;
  return (
    <Link href={`/mes/${month.month.slice(0, 7)}`} className="card block" data-testid="premios-mes">
      <p className="text-sm text-muted">Premios de {new Date(`${month.month}T00:00:00Z`).toLocaleDateString("es-ES", { timeZone: "UTC", month: "long", year: "numeric" })}</p>
      {MONTH_AWARDS.slice(0, 2).map((def) => {
        const a = month.awards.find((x) => x.key === def.key);
        return a && <p key={def.key} className="break-words font-semibold">{def.emoji} {def.label}: {a.holders.map((h) => h.display_name).join(" y ")}</p>;
      })}
    </Link>
  );
}

async function UltimaHora({ supabase }: { supabase: Db }) {
  const { data } = await supabase.rpc("press_issue", { p_id: null });
  const issue = (data ?? null) as Issue | null;
  const news = (issue?.items ?? []).slice(0, 3);
  if (!news.length && !issue?.pending) return null;
  return (
    <section className="card" data-testid="ultima-hora">
      <p className="text-xs uppercase tracking-wide text-accent">El Rajitas · {issue ? `${issueLabel(issue)} · ${editionDate(issue)}` : ""}</p>
      {news.map((n, i) => (
        <Link key={n.id} href={`/prensa/${n.id}`} className={`block ${i === 0 ? "mt-1 font-serif text-lg font-extrabold" : "mt-2 text-sm"}`}>
          {i > 0 && <span className="text-muted">{sectionOf(n)} · </span>}{headline(n, modalityLabel, recordLabel, humoLabel).title}
        </Link>
      ))}
      {issue?.pending && <p className="mt-2 text-sm text-muted">La redacción espera el cierre de votaciones.</p>}
      <Link href="/prensa" className="mt-2 block text-sm text-muted">Leer El Rajitas →</Link>
    </section>
  );
}
