import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { moderateAnswer, moderateNews } from "../../prensa/actions";

type Admin = {
  news: { id: string; kind: string; event_key: string; status: string; revision: number; opponent: string | null }[];
  answers: { id: string; name: string; opponent: string; answer: string; hidden: boolean }[];
};

// Moderación mínima de El Rajitas: estado de noticias y ocultar respuestas (nunca editarlas ni ver reacciones por persona).
export default async function AdminPrensaPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const { data } = await supabase.rpc("press_admin");
  const d = (data ?? { news: [], answers: [] }) as Admin;
  return (
    <>
      <Link href="/admin" className="inline-flex min-h-11 items-center text-sm text-muted">← Admin</Link>
      <h1>Moderar prensa</h1>
      <section className="card space-y-2">
        <h2 className="font-semibold">Respuestas de la zona mixta</h2>
        {!d.answers.length && <p className="text-sm text-muted">Sin respuestas.</p>}
        {d.answers.map((a) => (
          <form key={a.id} action={moderateAnswer} className="flex items-start justify-between gap-2 text-sm">
            <p className="min-w-0" style={{ overflowWrap: "anywhere" }}><strong>{a.name}</strong> (vs {a.opponent}): «{a.answer}»</p>
            <input type="hidden" name="id" value={a.id} />
            <input type="hidden" name="hidden" value={String(!a.hidden)} />
            <button className="btn-ghost shrink-0">{a.hidden ? "Mostrar" : "Ocultar"}</button>
          </form>
        ))}
      </section>
      <section className="card space-y-2">
        <h2 className="font-semibold">Noticias</h2>
        {d.news.map((n) => (
          <form key={n.id} action={moderateNews} className="flex items-center justify-between gap-2 text-sm">
            <span className="min-w-0">{n.kind}{n.opponent ? ` · vs ${n.opponent}` : ""} · r{n.revision} · <em>{n.status}</em></span>
            <input type="hidden" name="id" value={n.id} />
            <select name="status" defaultValue={n.status} aria-label="Estado" className="rounded border border-line bg-transparent p-1">
              <option value="published">Publicada</option>
              <option value="hidden">Oculta</option>
              <option value="draft">Borrador</option>
              <option value="void">Anulada</option>
            </select>
            <button className="btn-ghost shrink-0">Guardar</button>
          </form>
        ))}
      </section>
    </>
  );
}
