import type { SupabaseClient } from "@supabase/supabase-js";
import { ActionForm } from "../../ui";
import { setSuggestionDone } from "./actions";
import { Count, Section } from "./admin-ui";

type S = { id: string; ticket_no: number; author_name: string | null; body: string; created_at: string; done: boolean; players: { display_name: string } | null };

const MAX = 200;

// Buzón de sugerencias (la RLS solo deja leerlo a los administradores).
export async function Suggestions({ supabase }: { supabase: SupabaseClient }) {
  const { data } = await supabase
    .from("suggestions")
    .select("id,ticket_no,author_name,body,created_at,done,players(display_name)")
    .order("done")
    .order("created_at", { ascending: false })
    .limit(MAX + 1);
  const all = (data ?? []) as unknown as S[];
  const more = all.length > MAX;
  const items = all.slice(0, MAX);
  const open = items.filter((s) => !s.done).length;

  return (
    <Section fold icon="chat" title="Buzón de rajadas de la app" desc="Ideas del equipo" open={open > 0} badge={open > 0 && <Count n={open} />}>
      {items.length ? (
        <ul className="flex flex-col">
          {items.map((s) => (
            <li key={s.id} className={`border-b border-line py-3 first:pt-0 last:border-0 last:pb-0 ${s.done ? "opacity-60" : ""}`}>
              <p className="text-xs text-muted">
                #{s.ticket_no} · {s.author_name ?? s.players?.display_name ?? "Jugador eliminado"} · {new Date(s.created_at).toLocaleDateString("es-ES", { day: "numeric", month: "short", timeZone: "Europe/Madrid" })}
              </p>
              <p className="mt-1 whitespace-pre-wrap break-words text-sm">{s.body}</p>
              <ActionForm action={setSuggestionDone.bind(null, s.id, !s.done)}>
                <button className="btn-ghost mt-2 min-h-11 text-sm">{s.done ? "Reabrir" : "Marcar como leída"}</button>
              </ActionForm>
            </li>
          ))}
        </ul>
      ) : (
        <p className="text-sm text-muted">Aún no hay sugerencias.</p>
      )}
      {more && <p className="mt-3 text-xs text-muted">Mostrando las {MAX} más recientes</p>}
    </Section>
  );
}
