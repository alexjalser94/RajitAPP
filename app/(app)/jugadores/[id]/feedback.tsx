import { BadgeIcon } from "@/lib/badge-icon";
import type { CommentItem } from "@/lib/reactions";
import { ReactableComment } from "../../comment-reactions";
import { MoreList } from "./more-list";

// "Lo que dicen de ti": datos anónimos de la RPC player_feedback; resumen por plantillas (sin IA).
export type BadgeCount = { label: string; emoji: string; n: number };
export type Feedback = {
  n_matches: number;
  n_ratings: number;
  avg_score: number | null;
  n_comments: number;
  top_positive: BadgeCount[];
  top_negative: BadgeCount[];
  // 0067: todas las chapas recibidas, de más a menos (ausente con el RPC anterior).
  badges?: (BadgeCount & { key: string; kind: "positive" | "negative" })[];
  comments: string[];
  // 0083: mismos comentarios con clave y reacciones (ausente con el RPC anterior).
  comment_items?: CommentItem[];
};

const VISIBLE = 6;
const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;
const list = (bs: BadgeCount[]) =>
  bs.map((b) => `«${b.label}» (${b.n})`).reduce((acc, s, i, a) => (i === 0 ? s : `${acc}${i === a.length - 1 ? " y " : ", "}${s}`), "");

export function feedbackSummary(f: Feedback, self: boolean): string | null {
  if (!f.n_ratings || f.avg_score == null) return null;
  const avg = Number(f.avg_score);
  const s = [
    `${self ? "Has recibido" : "Ha recibido"} ${plural(f.n_ratings, "valoración", "valoraciones")} y ${plural(f.n_comments, "comentario", "comentarios")} en ${plural(f.n_matches, "partido", "partidos")}.`,
    `Nota media ${avg.toLocaleString("es-ES", { maximumFractionDigits: 1 })}: ${
      avg >= 8 ? "el equipo lo tiene claro, nivelazo." : avg >= 6.5 ? "buen rendimiento en general." : avg >= 5 ? "cumple, con margen de mejora." : "toca remontar."
    }`,
  ];
  if (f.top_positive.length) s.push(`Lo más destacado: ${list(f.top_positive)}.`);
  if (f.top_negative.length) s.push(`A mejorar: ${list(f.top_negative)}.`);
  return s.join(" ");
}

export function PlayerFeedback({ data, self, name }: { data: Feedback | null; self: boolean; name: string }) {
  const summary = data && feedbackSummary(data, self);
  const comments: CommentItem[] = data?.comment_items ?? (data?.comments ?? []).map((text) => ({ text }));
  const card = (c: CommentItem, i: number) => (
    <li key={c.key ?? i} className="card text-sm">
      <ReactableComment item={c} />
    </li>
  );
  return (
    <section aria-labelledby="feedback-t" className="flex flex-col gap-2">
      <p className="eyebrow">Anónimo</p>
      <h2 id="feedback-t">{self ? "Lo que dicen de ti" : `Lo que dicen de ${name}`}</h2>
      {summary ? (
        <p className="card text-sm">{summary}</p>
      ) : (
        <p className="card text-sm text-muted">
          Aún no hay comentarios visibles. Se muestran cuando cierra la votación del partido y hay al menos 3 valoraciones.
        </p>
      )}
      {!!data?.badges?.length && (
        <ul className="card flex flex-wrap gap-2" aria-label="Chapas recibidas">
          {data.badges.map((b) => (
            <li key={b.key} className={`chip ${b.kind === "positive" ? "text-success" : "text-danger"}`} title={b.label}>
              <BadgeIcon k={b.key} emoji={b.emoji} label={b.label} className="h-7 w-7" />
              <span className="text-ink">{b.label}</span>
              <span className="font-mono font-bold">×{b.n}</span>
            </li>
          ))}
        </ul>
      )}

      {!!comments.length && (
        <MoreList items={comments.map(card)} visible={VISIBLE} />
      )}
    </section>
  );
}
