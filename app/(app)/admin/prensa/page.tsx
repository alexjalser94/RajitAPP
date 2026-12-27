import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { headline, issueLabel, type News } from "@/lib/press";
import { modalityLabel } from "@/lib/challenges";
import { recordLabel } from "@/lib/records";
import { label as humoLabel } from "@/lib/humometro";
import { moderateAnswer, moderateCoach, moderateNews, resolveWeek, setIssueCover, setIssueState } from "../../prensa/actions";

type Admin = {
  news: { id: string; kind: string; event_key: string; status: string; revision: number; opponent: string | null }[];
  answers: { id: string; name: string; opponent: string; answer: string; hidden: boolean }[];
};
type AItem = { news_id: string; kind: string; event_key: string; status: string; ord: number | null; reason: string | null; params: Record<string, unknown> };
type AIssues = {
  issues: { id: string; issue_type: "ordinaria" | "extra"; serial: number | null; state: string; week_start: string | null; season_label: string | null; partial: boolean; backfill: boolean; items: AItem[] }[];
  pending: { week_start: string; nominal_monday: string; open_matches: number } | null;
  coach: { id: string; name: string; opponent: string; slot: number; status: string; answer: string; hidden: boolean }[];
};
const REASON: Record<string, string> = { cap_persona: "tope por persona", max_10: "máximo de 10" };
const STATE: Record<string, string> = { published: "publicada", omitted: "omitida", hidden: "oculta", draft: "borrador", void: "anulada" };
// Titular de un item de ejemplar (sin jugadores: solo para identificarlo; el titular real se ve en /prensa).
const title = (i: AItem) => headline({ id: i.news_id, event_key: i.event_key, kind: i.kind as News["kind"], match_id: null, params: i.params, revision: 1, status: i.status,
  played_on: null, jornada: null, players: {}, reactions: { counts: {}, mine: null }, interviews: null }, modalityLabel, recordLabel, humoLabel).title;

// Moderación de El Rajitas: ejemplares, estado de noticias y ocultar respuestas (nunca editarlas ni ver reacciones por persona).
export default async function AdminPrensaPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const [{ data }, { data: ai }] = await Promise.all([supabase.rpc("press_admin"), supabase.rpc("press_issues_admin")]);
  const d = (data ?? { news: [], answers: [] }) as Admin;
  const a = (ai ?? { issues: [], pending: null, coach: [] }) as AIssues;
  return (
    <>
      <Link href="/admin" className="inline-flex min-h-11 items-center text-sm text-muted">← Admin</Link>
      <h1>Moderar prensa</h1>
      <section className="card space-y-2" data-testid="admin-ejemplares">
        <h2 className="font-semibold">Ejemplares</h2>
        {a.pending && (
          <div className="rounded border border-line p-2 text-sm">
            <p>Semana del {a.pending.week_start} pendiente (edición del {a.pending.nominal_monday}): {a.pending.open_matches} partido(s) sin cerrar.</p>
            <div className="mt-2 flex gap-2">
              {(["publish", "omit"] as const).map((act) => (
                <form key={act} action={resolveWeek} className="flex-1">
                  <input type="hidden" name="ws" value={a.pending!.week_start} />
                  <input type="hidden" name="action" value={act} />
                  <button className="btn-ghost min-h-11 w-full">{act === "publish" ? "Publicar parcial" : "Omitir semana"}</button>
                </form>
              ))}
            </div>
          </div>
        )}
        {!a.issues.length && <p className="text-sm text-muted">Sin ejemplares.</p>}
        {a.issues.map((i) => (
          <details key={i.id} className="rounded border border-line p-2 text-sm">
            <summary className="min-h-11 cursor-pointer">
              {i.state === "omitted" ? "Omitida" : issueLabel(i)} · {i.week_start ?? "extra"} · <em>{STATE[i.state] ?? i.state}</em>{i.backfill ? " · archivo" : ""}{i.partial ? " · parcial" : ""}
            </summary>
            {i.state !== "omitted" && (
              <form action={setIssueState} className="mt-2">
                <input type="hidden" name="id" value={i.id} />
                <input type="hidden" name="state" value={i.state === "hidden" ? "published" : "hidden"} />
                <button className="btn-ghost min-h-11">{i.state === "hidden" ? "Restaurar ejemplar" : "Ocultar ejemplar"}</button>
                <p className="mt-1 text-xs text-muted">Ocultar solo lo quita del listado de ediciones: sus noticias siguen visibles; modéralas una a una.</p>
              </form>
            )}
            <ul className="mt-2 space-y-1">
              {i.items.map((it) => (
                <li key={it.news_id} className="flex min-w-0 items-center justify-between gap-2">
                  <span className="min-w-0 break-words">
                    {it.ord ?? "—"}. {title(it)} <span className="text-muted">({it.kind}{it.status !== "published" ? ` · ${STATE[it.status] ?? it.status}` : ""}{it.reason ? ` · descartada: ${REASON[it.reason] ?? it.reason}` : ""})</span>
                  </span>
                  {it.ord != null && it.ord > 1 && (
                    <form action={setIssueCover} className="shrink-0">
                      <input type="hidden" name="issue" value={i.id} />
                      <input type="hidden" name="news" value={it.news_id} />
                      <button className="btn-ghost min-h-11">Portada</button>
                    </form>
                  )}
                </li>
              ))}
            </ul>
          </details>
        ))}
      </section>
      <section className="card space-y-2">
        <h2 className="font-semibold">Rueda de prensa del DT</h2>
        {!a.coach.length && <p className="text-sm text-muted">Sin respuestas.</p>}
        {a.coach.map((c) => (
          <form key={c.id} action={moderateCoach} className="flex items-start justify-between gap-2 text-sm">
            <p className="min-w-0" style={{ overflowWrap: "anywhere" }}><strong>{c.name}</strong> (vs {c.opponent}, pregunta {c.slot}): «{c.answer}»</p>
            <input type="hidden" name="id" value={c.id} />
            <input type="hidden" name="hidden" value={String(!c.hidden)} />
            <button className="btn-ghost min-h-11 shrink-0">{c.hidden ? "Mostrar" : "Ocultar"}</button>
          </form>
        ))}
      </section>
      <section className="card space-y-2">
        <h2 className="font-semibold">Respuestas de la zona mixta</h2>
        {!d.answers.length && <p className="text-sm text-muted">Sin respuestas.</p>}
        {d.answers.map((x) => (
          <form key={x.id} action={moderateAnswer} className="flex items-start justify-between gap-2 text-sm">
            <p className="min-w-0" style={{ overflowWrap: "anywhere" }}><strong>{x.name}</strong> (vs {x.opponent}): «{x.answer}»</p>
            <input type="hidden" name="id" value={x.id} />
            <input type="hidden" name="hidden" value={String(!x.hidden)} />
            <button className="btn-ghost min-h-11 shrink-0">{x.hidden ? "Mostrar" : "Ocultar"}</button>
          </form>
        ))}
      </section>
      <section className="card space-y-2">
        <h2 className="font-semibold">Noticias</h2>
        {d.news.map((n) => (
          <form key={n.id} action={moderateNews} className="flex items-center justify-between gap-2 text-sm">
            <span className="min-w-0">{n.kind}{n.opponent ? ` · vs ${n.opponent}` : ""} · r{n.revision} · <em>{STATE[n.status] ?? n.status}</em></span>
            <input type="hidden" name="id" value={n.id} />
            <select key={n.status} name="status" defaultValue={n.status === "void" ? "hidden" : n.status} aria-label="Estado" className="rounded border border-line bg-transparent p-1">
              <option value="published">Publicada</option>
              <option value="hidden">Oculta</option>
              <option value="draft">Borrador</option>
            </select>
            <button className="btn-ghost shrink-0">Guardar</button>
          </form>
        ))}
      </section>
    </>
  );
}
