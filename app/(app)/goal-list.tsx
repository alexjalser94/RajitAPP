import { DIFFICULTY, STATE_LABEL, fmtReward, goalName, goalPct, goalTarget, type GoalSlot } from "@/lib/goals";

// Pintado de objetivos en curso, propios (/perfil/objetivos) y ajenos (ficha). void_reason solo llega al dueño.
export function GoalList({ slots }: { slots: GoalSlot[] }) {
  return (
    <ul className="space-y-3">
      {slots.map((s) => {
        const pct = goalPct(s);
        return (
          <li key={s.slot} className="space-y-1" data-testid="objetivo">
            <div className="flex items-baseline justify-between gap-2">
              <span className="font-semibold">{s.rules_version !== 2 && s.slot === 5 ? "🤝 " : ""}{goalName(s.key, s.t)}</span>
              <span className="shrink-0 text-xs text-muted">{DIFFICULTY[s.difficulty]?.label} · {fmtReward(s.reward ?? s.potential ?? DIFFICULTY[s.difficulty]?.reward ?? 0)}
                {!!s.paid && " cobrado"}</span>
            </div>
            <p className="text-sm">{goalTarget(s.key, s.t, s.x)}</p>
            {pct != null && <div className="h-2 rounded bg-line-strong"><div className="h-2 rounded bg-brand" style={{ width: `${pct}%` }} /></div>}
            <p className="text-xs text-muted">
              {s.value != null && pct == null && `Ahora: ${s.value.toLocaleString("es-ES", { maximumFractionDigits: 2 })} · `}
              {s.projection != null && pct != null && s.projection !== s.value && `Proyección: ${Math.round(s.projection)} · `}
              {STATE_LABEL[s.result ?? s.state ?? ""] ?? ""}
              {s.result === "void" && s.void_reason && ` (${s.void_reason === "no_juega" ? "no jugaste suficiente" : s.void_reason === "lesion" ? "lesión" : s.void_reason === "admin" ? "decisión del admin" : "sin datos"})`}
            </p>
          </li>
        );
      })}
    </ul>
  );
}
