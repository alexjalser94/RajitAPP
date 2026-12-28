import Link from "next/link";
import { modalityLabel } from "@/lib/challenges";
import { recordLabel } from "@/lib/records";
import { label as humoLabel } from "@/lib/humometro";
import { COACH_QUESTION, NO_COMMENT, QUESTION, frontPage, headline, sectionOf, type News } from "@/lib/press";
import { NewsReactions } from "./press-ui";

const fmt = (d: string | null) => (d ? new Date(`${d}T12:00:00`).toLocaleDateString("es-ES", { day: "numeric", month: "short" }) : "");

// Noticia de El Rajitas. full = con zona mixta (página de detalle).
export function NewsCard({ n, full = false, cover = false }: { n: News; full?: boolean; cover?: boolean }) {
  const h = headline(n, modalityLabel, recordLabel, humoLabel);
  const front = cover ? frontPage(n) : null;
  return (
    <article className="card min-w-0 break-words" data-testid="noticia">
      <p className="text-xs uppercase tracking-wide text-accent">
        {sectionOf(n)}{n.played_on ? ` · ${fmt(n.played_on)}` : ""}{n.revision > 1 ? " · Rectificada" : ""}
      </p>
      {front && (
        <div className="text-center" data-portada={front.id}>
          <p className="rajitas-cintillo">{front.kicker}</p>
          <p className="rajitas-titular">{front.banner}</p>
          <p className="rajitas-vineta" aria-hidden>{front.emoji}</p>
        </div>
      )}
      <h2 className={`mt-1 font-serif font-extrabold ${cover ? "text-2xl" : "text-xl"}`}>
        {full ? h.title : <Link href={`/prensa/${n.id}`}>{h.title}</Link>}
      </h2>
      <div className={`rajitas-cuerpo text-sm ${cover ? "sm:columns-2" : ""}`}>
        {h.body.map((b, i) => <p key={i}>{b}</p>)}
      </div>
      {n.kind === "mensual" && typeof n.params.month === "string" && (
        <Link href={`/mes/${n.params.month}`} className="mt-1 block text-sm text-muted">Ver todos los premios →</Link>
      )}
      {n.kind === "rajada" && n.match_id && (
        <Link href={`/partidos/${n.match_id}/resumen`} className="mt-1 block text-sm text-muted">Ver el partido →</Link>
      )}
      {full && n.interviews && n.interviews.length > 0 && (
        <section className="mt-3 space-y-2">
          <h3 className="text-sm font-semibold">Zona mixta</h3>
          {n.interviews.map((iv) => (
            <div key={iv.player_id} className="text-sm">
              <p className="text-muted">{iv.name}: {QUESTION[iv.question_key]}</p>
              <p className={iv.status === "pending" ? "text-muted" : undefined} style={{ overflowWrap: "anywhere" }}>
                {iv.status === "answered" ? (iv.answer ? `«${iv.answer}»` : "Respuesta no disponible.")
                  : iv.status === "pending" ? "Pendiente de respuesta." : iv.status === "declined" ? NO_COMMENT : "No ha respondido dentro del plazo."}
              </p>
            </div>
          ))}
        </section>
      )}
      {full && n.coach && n.coach.length > 0 && (
        <section className="mt-3 space-y-2" data-testid="banquillo">
          <h3 className="text-sm font-semibold">El banquillo eléctrico</h3>
          {n.coach.map((c) => (
            <div key={c.slot} className="min-w-0 text-sm">
              <p className="text-muted">{c.name}: {COACH_QUESTION[c.tone][c.slot - 1]}</p>
              <p className={c.status === "pending" ? "text-muted" : undefined} style={{ overflowWrap: "anywhere" }}>
                {c.status === "answered" ? (c.answer ? `«${c.answer}»` : "Respuesta no disponible.")
                  : c.status === "pending" ? "Pendiente de respuesta." : c.status === "declined" ? NO_COMMENT : "No ha respondido dentro del plazo."}
              </p>
            </div>
          ))}
        </section>
      )}
      <NewsReactions id={n.id} reactions={n.reactions} />
    </article>
  );
}
