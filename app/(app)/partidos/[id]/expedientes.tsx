import type { SupabaseClient } from "@supabase/supabase-js";
import { DIFFICULTY, STATE_LABEL, type MissionFile } from "@/lib/missions";

// Expedientes desclasificados (0095): match_missions solo devuelve algo con la votación cerrada (results_visible).
export async function Expedientes({ supabase, matchId }: { supabase: SupabaseClient; matchId: string }) {
  const { data } = await supabase.rpc("match_missions", { p_match: matchId });
  const files = (data ?? []) as MissionFile[];
  if (!files.length) return null;
  return (
    <section className="card space-y-2" data-testid="expedientes">
      <h2 className="font-semibold">🗂️ Expedientes desclasificados</h2>
      <ul className="space-y-2 text-sm">
        {files.map((f) => (
          <li key={f.player_id} className="rounded-[var(--me-radius-sm)] border border-line p-3">
            <p className="flex justify-between gap-2">
              <strong className="truncate">{f.display_name}</strong>
              <span className={f.state === "completed" ? "text-accent" : f.state === "failed" ? "text-danger" : "text-muted"}>
                {STATE_LABEL[f.state]}{f.state === "completed" ? ` · +${Number(f.reward).toLocaleString("es-ES")} €` : f.state === "failed" ? " · 0 €" : ""}
              </span>
            </p>
            <p>{f.name} <span className="text-xs text-muted">({DIFFICULTY[f.difficulty].label}{f.role === "coach" ? ", DT" : ""})</span></p>
            <p className="text-xs text-muted">{f.goal}</p>
          </li>
        ))}
      </ul>
    </section>
  );
}
