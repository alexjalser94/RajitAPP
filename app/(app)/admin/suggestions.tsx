import type { SupabaseClient } from "@supabase/supabase-js";
import { ActionForm } from "../../ui";
import { setSuggestionDone } from "./actions";

type S = { id: string; body: string; created_at: string; done: boolean; players: { display_name: string } | null };

// Buzón de sugerencias (la RLS solo deja leerlo a los administradores).
export async function Suggestions({ supabase }: { supabase: SupabaseClient }) {
  const { data } = await supabase
    .from("suggestions")
    .select("id,body,created_at,done,players(display_name)")
    .order("done")
    .order("created_at", { ascending: false })
    .limit(50);
  const items = (data ?? []) as unknown as S[];
  const open = items.filter((s) => !s.done).length;

  return (
    <section className="card">
      <h2 className="mb-2 font-semibold">Buzón de sugerencias {open > 0 && <span className="text-sm text-accent">({open} nuevas)</span>}</h2>
      {items.length ? (
        <ul className="flex flex-col gap-3">
          {items.map((s) => (
            <li key={s.id} className={`border-b border-line pb-3 last:border-0 ${s.done ? "opacity-60" : ""}`}>
              <p className="text-xs text-muted">
                {s.players?.display_name ?? "—"} · {new Date(s.created_at).toLocaleDateString("es-ES", { day: "numeric", month: "short", timeZone: "Europe/Madrid" })}
              </p>
              <p className="mt-1 whitespace-pre-wrap text-sm">{s.body}</p>
              <ActionForm action={setSuggestionDone.bind(null, s.id, !s.done)}>
                <button className="btn-ghost mt-2 min-h-11 text-sm">{s.done ? "Reabrir" : "Marcar como leída"}</button>
              </ActionForm>
            </li>
          ))}
        </ul>
      ) : (
        <p className="text-sm text-muted">Aún no hay sugerencias.</p>
      )}
    </section>
  );
}
