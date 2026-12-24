import Link from "next/link";
import { modalityLabel } from "@/lib/challenges";
import { recordLabel } from "@/lib/records";
import { label as humoLabel } from "@/lib/humometro";
import { NO_COMMENT, QUESTION, SECTION, headline, type News } from "@/lib/press";
import { NewsReactions } from "./press-ui";

const fmt = (d: string | null) => (d ? new Date(`${d}T12:00:00`).toLocaleDateString("es-ES", { day: "numeric", month: "short" }) : "");

// Noticia de El Rajitas. full = con zona mixta (página de detalle).
export function NewsCard({ n, full = false }: { n: News; full?: boolean }) {
  const h = headline(n, modalityLabel, recordLabel, humoLabel);
  return (
    <article className="card" data-testid="noticia">
      <p className="text-xs uppercase tracking-wide text-accent">
        {SECTION[n.kind]}{n.played_on ? ` · ${fmt(n.played_on)}` : ""}{n.revision > 1 ? " · Rectificada" : ""}
      </p>
      <h2 className="mt-1 font-serif text-xl font-extrabold">
        {full ? h.title : <Link href={`/prensa/${n.id}`}>{h.title}</Link>}
      </h2>
      {h.body.map((b, i) => <p key={i} className="text-sm">{b}</p>)}
      {full && n.interviews && n.interviews.length > 0 && (
        <section className="mt-3 space-y-2">
          <h3 className="text-sm font-semibold">Zona mixta</h3>
          {n.interviews.map((iv) => (
            <div key={iv.player_id} className="text-sm">
              <p className="text-muted">{iv.name}: {QUESTION[iv.question_key]}</p>
              <p className={iv.status === "pending" ? "text-muted" : undefined} style={{ overflowWrap: "anywhere" }}>
                {iv.status === "answered" ? (iv.answer ? `«${iv.answer}»` : "Respuesta retirada por moderación.")
                  : iv.status === "pending" ? "Pendiente de respuesta." : iv.status === "declined" ? "Sin comentarios." : NO_COMMENT}
              </p>
            </div>
          ))}
        </section>
      )}
      <NewsReactions id={n.id} reactions={n.reactions} />
    </article>
  );
}
