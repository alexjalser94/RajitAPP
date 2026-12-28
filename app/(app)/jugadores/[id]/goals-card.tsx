import type { createClient } from "@/lib/supabase/server";
import { rpcErrorMessage, safeMessage } from "@/lib/session";
import { GoalList } from "../../goal-list";
import { DIFFICULTY, GRADE_LABEL, STATE_LABEL, fmtReward, goalName, goalTarget, type GoalCommitment } from "@/lib/goals";

type Db = Awaited<ReturnType<typeof createClient>>;

// Objetivos en curso, compromiso y boletines de cualquier jugador (0102, 0179), en solo lectura.
export async function GoalsCard({ supabase, playerId }: { supabase: Db; playerId: string }) {
  const { data, error } = await supabase.rpc("player_goal_commitment", { p_player: playerId });
  if (error) {
    return (
      <section className="card space-y-2" data-testid="objetivos-jugador">
        <h2 className="font-semibold">Objetivos de temporada</h2>
        <p className="text-sm text-danger" role="alert">{safeMessage(rpcErrorMessage(error.message))}</p>
      </section>
    );
  }
  const c = data as GoalCommitment | null;
  if (!c || (!c.current && !c.goals.length && !c.history.length)) return null;
  // El compromiso v1 ya sale en su propia línea.
  const goals = c.current ? c.goals.filter((g) => g.rules_version === 2 || g.slot !== 5) : c.goals;
  return (
    <section className="card space-y-2" data-testid="objetivos-jugador">
      <h2 className="font-semibold">Objetivos de temporada</h2>
      {c.current && (
        <p className="text-sm" data-testid="compromiso-publico">
          🤝 Se compromete a: <strong>{goalName(c.current.key, c.current.t)}</strong> · {goalTarget(c.current.key, c.current.t, c.current.x)}
          <span className="block text-xs text-muted">
            {DIFFICULTY[c.current.difficulty]?.label} · {STATE_LABEL[c.current.result ?? c.current.state ?? ""] ?? ""}
          </span>
        </p>
      )}
      {goals.length > 0 && <GoalList slots={goals} />}
      {c.history.map((h) => (
        <details key={h.season_id}>
          <summary className="min-h-11 cursor-pointer py-2 text-sm font-semibold">
            {h.season}: {h.grade ? GRADE_LABEL[h.grade] ?? h.grade : "Sin nota"} · {h.completed}/{h.valid} · {fmtReward(h.total)}
          </summary>
          <ul className="space-y-1 text-sm">
            {(h.goals ?? []).map((g) => (
              <li key={g.slot} className="flex justify-between gap-2">
                <span className="min-w-0">{g.rules_version !== 2 && g.slot === 5 ? "🤝 " : ""}{goalName(g.key, g.t)}</span>
                <span className="shrink-0 text-muted">{STATE_LABEL[g.result ?? ""] ?? ""}{g.reward ? ` ${fmtReward(g.reward)}` : ""}</span>
              </li>
            ))}
          </ul>
        </details>
      ))}
    </section>
  );
}
