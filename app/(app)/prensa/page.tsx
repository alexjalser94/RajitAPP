import Link from "next/link";
import { requireMember } from "@/lib/session";
import { editionDate, issueLabel, type Issue, type MyCoachQ, type MyInterview } from "@/lib/press";
import { NewsCard } from "./news-card";
import { PaperPages } from "./paper-pages";
import { InterviewForm } from "./press-ui";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const fmtDay = (d: string) => new Date(d).toLocaleDateString("es-ES", { timeZone: "Europe/Madrid", day: "numeric", month: "long" });

// El Rajitas (0114): ejemplar semanal; ?n=<id> abre uno de la hemeroteca. Textos de plantilla (lib/press.ts).
export default async function PrensaPage({ searchParams }: PageProps<"/prensa">) {
  const sp = await searchParams;
  const n = typeof sp.n === "string" && UUID.test(sp.n) ? sp.n : null;
  const { supabase } = await requireMember();
  const [{ data }, { data: ivs }, { data: cqs }] = await Promise.all([
    supabase.rpc("press_issue", { p_id: n }),
    supabase.rpc("my_press_interviews"),
    supabase.rpc("my_coach_questions"),
  ]);
  const issue = (data ?? null) as Issue | null;
  const now = new Date().getTime();
  // Editables hasta el plazo, también tras responder o declinar; las caducadas no se muestran.
  const open = <T extends { status: string; deadline: string }>(l: T[]) => l.filter((x) => x.status !== "expired" && new Date(x.deadline).getTime() > now);
  const mine = open((ivs ?? []) as MyInterview[]);
  const coach = open((cqs ?? []) as MyCoachQ[]);
  const [cover, ...rest] = issue?.items ?? [];
  // Portada sola en la página 1; el resto de dos en dos y la previa al final.
  const pages = cover ? [<NewsCard key={cover.id} n={cover} full cover />] : [];
  for (let i = 0; i < rest.length; i += 2) {
    pages.push(<div key={rest[i].id} className="flex flex-col gap-3">{rest.slice(i, i + 2).map((x) => <NewsCard key={x.id} n={x} />)}</div>);
  }
  if (issue?.preview) {
    pages.push(
      <section key="previa" className="card min-w-0 break-words" data-testid="previa">
        <p className="text-xs uppercase tracking-wide text-accent">La bola de cristal</p>
        <p className="font-semibold">Próximo partido: vs {issue.preview.opponent}</p>
        <p className="text-sm text-muted">
          {new Date(`${issue.preview.played_on}T12:00:00`).toLocaleDateString("es-ES", { weekday: "long", day: "numeric", month: "long" })}
          {issue.preview.venue ? ` · ${issue.preview.venue}` : ""}
        </p>
      </section>,
    );
  }
  return (
    <>
      <header className="text-center">
        <h1 className="rajitas-nombre">El Rajitas</h1>
        <p className="text-sm italic text-muted">Mucho fútbol, poco talento.</p>
        {issue && (
          <p className="rajitas-fecha" data-testid="prensa-numero">
            {issueLabel(issue)}{issue.nominal_monday ? ` · ${editionDate(issue)}` : ""}
            {issue.issue_type === "extra" ? " · Extraordinaria" : ""}{issue.partial ? " · Edición parcial" : ""}{issue.backfill && issue.serial != null ? " · Archivo" : ""}
            {issue.published_at && issue.nominal_monday && issue.published_at.slice(0, 10) > issue.nominal_monday ? ` · Publicada el ${fmtDay(issue.published_at)}` : ""}
          </p>
        )}
        <Link href="/prensa/hemeroteca" className="inline-flex min-h-11 items-center text-sm text-accent">Hemeroteca</Link>
      </header>
      {issue?.pending && <p className="card text-sm text-muted">La redacción espera el cierre de votaciones para el próximo número.</p>}
      {mine.map((iv) => <InterviewForm key={iv.id} iv={iv} />)}
      {coach.map((q) => <InterviewForm key={q.id} iv={q} coach />)}
      {!cover && <p className="card text-muted" data-testid="prensa-vacia">Sin noticias: la redacción espera a que cierre la votación.</p>}
      {pages.length > 0 && <PaperPages key={issue?.id}>{pages}</PaperPages>}
    </>
  );
}
