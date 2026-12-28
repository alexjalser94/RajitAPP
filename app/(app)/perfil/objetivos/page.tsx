import Link from "next/link";
import { requireMember, rpcErrorMessage, safeMessage } from "@/lib/session";
import { ActionForm, ConfirmButton } from "../../../ui";
import { GoalList } from "../../goal-list";
import { DIFFICULTY, GRADE_LABEL, commitPenalty, fmtReward, goalName, goalTarget, type GoalOptions, type MyGoals } from "@/lib/goals";
import { Builder } from "./builder";
import { commitGoal } from "./actions";

const fmtDate = (d: string) => new Date(d).toLocaleString("es-ES", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });

// OPERACIÓN RAJITAS: v1 (0102, 4 objetivos + compromiso público) o v2 (0128, 5 elegidos por el jugador). Progreso provisional hasta el cierre.
export default async function ObjetivosPage() {
  const { supabase } = await requireMember();
  const [{ data, error }, opts] = await Promise.all([supabase.rpc("my_goals"), supabase.rpc("goal_options")]);
  const g = data as MyGoals | null;
  if (opts.error) console.error("objetivos: goal_options", opts.error.message);
  const o = opts.data as GoalOptions | null;
  const v2 = g?.slots.some((s) => s.rules_version === 2) ?? false;
  return (
    <>
      <header>
        <h1>Objetivos de temporada</h1>
        <p className="text-sm text-muted">
          OPERACIÓN RAJITAS{g?.season ? ` · ${g.season}` : ""}. El resto del equipo puede ver tus objetivos y tu progreso.
        </p>
      </header>
      {opts.error && <p className="card text-sm text-danger" role="alert">{safeMessage(rpcErrorMessage(opts.error.message))}</p>}
      {o?.open && o.deadline && <Builder options={o.options} planned={o.planned} deadline={fmtDate(o.deadline)} />}
      {error ? (
        <p className="card text-sm text-danger" role="alert">{safeMessage(rpcErrorMessage(error.message))}</p>
      ) : !g || (!g.slots.length && !g.offer) ? (
        !o?.open &&
        <p className="card text-sm text-muted">Aún no tienes objetivos: hacen falta al menos 3 partidos por jugar en la temporada.</p>
      ) : (
        <>
          {g.settlement && (
            <section className="card space-y-1" data-testid="objetivos-boletin">
              <h2 className="font-semibold">Boletín final</h2>
              <p className="text-sm">
                {g.settlement.grade ? <strong>{GRADE_LABEL[g.settlement.grade] ?? g.settlement.grade}</strong> : "Sin nota"} · {g.settlement.completed}/{g.settlement.valid} cumplidos · {fmtReward(g.settlement.total)}
                {g.settlement.bonus > 0 && ` (incluye ${fmtReward(g.settlement.bonus)} por 5/5)`}
              </p>
            </section>
          )}
          <section className="card space-y-3" data-testid="objetivos">
            <p className="text-xs text-muted">
              {v2 ? `Objetivos firmados. Solo cuentan los partidos posteriores a la firma${g.planned ? ` (quedaban unos ${g.planned})` : ""}.` : `${g.played} jugados${g.planned ? ` de ${g.planned} previstos` : ""}`}
            </p>
            <GoalList slots={g.slots} />
          </section>
          {g.offer && (
            <section className="card space-y-2" data-testid="objetivos-compromiso">
              <h2 className="font-semibold">Firma tu compromiso</h2>
              <p className="text-sm text-muted">
                Elige uno antes del {fmtDate(g.offer.deadline)}. Si lo cumples cobras su recompensa; si lo fallas pierdes la mitad. Será público e inamovible.
              </p>
              <ul className="space-y-2">
                {g.offer.options.map((o, i) => (
                  <li key={o.key} className="flex items-center justify-between gap-2">
                    <span className="min-w-0 text-sm">
                      <strong>{goalName(o.key, o.params.t)}</strong> · {goalTarget(o.key, o.params.t)}
                      <span className="block text-xs text-muted">{DIFFICULTY[o.difficulty].label}: {fmtReward(DIFFICULTY[o.difficulty].reward)} / {fmtReward(commitPenalty(o.difficulty))}</span>
                    </span>
                    <ActionForm action={commitGoal.bind(null, i + 1)} className="shrink-0">
                      <ConfirmButton className="btn" message="El compromiso será público y no se puede cambiar. ¿Firmar?">Firmar</ConfirmButton>
                    </ActionForm>
                  </li>
                ))}
              </ul>
            </section>
          )}
          {g.expired && <p className="card text-sm text-muted">No firmaste compromiso a tiempo esta temporada.</p>}
        </>
      )}
      <Link href="/perfil" className="inline-flex min-h-11 items-center text-sm text-accent underline">Volver al perfil</Link>
    </>
  );
}
