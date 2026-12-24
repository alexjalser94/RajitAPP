import type { SupabaseClient } from "@supabase/supabase-js";
import { fmt2, label, type MatchExpectations, type MyExpectation } from "@/lib/humometro";
import { HumometroForm } from "./humometro-form";
import { saveExpectation } from "./actions";

const n1 = (v: number) => v.toLocaleString("es-ES", { minimumFractionDigits: 1, maximumFractionDigits: 1 });

// Humómetro (0111): pronóstico propio hasta el kickoff; el de todos solo tras cerrar la votación (RPC: null antes).
// Nunca lee tablas: solo my_expectation y match_expectations.
export async function Humometro({ supabase, matchId, names }: { supabase: SupabaseClient; matchId: string; names: Record<string, string> }) {
  const [mine, all] = await Promise.all([
    supabase.rpc("my_expectation", { p_match: matchId }),
    supabase.rpc("match_expectations", { p_match: matchId }),
  ]);
  if (mine.error || all.error) return <section id="humometro" className="card text-sm text-muted">No se pudo cargar el Humómetro.</section>;
  const e = mine.data as MyExpectation | null;
  const x = all.data as MatchExpectations | null;
  if (!e) return null;
  // Sin nota suficiente no hay diferencia, pero el MVP declarado sí se muestra.
  const list = x?.items.filter((i) => i.d_rating != null || i.exp_mvp != null) ?? [];
  // Sin pronóstico previo my_expectation devuelve state null: el formulario debe verse igualmente.
  const showForm = (e.state === "open" || !e.mine) && e.open && e.eligible;
  if (!showForm && !e.mine && !list.length) return null;
  const c = e.calib;
  const name = (id: string) => names[id] ?? "Alguien";
  const who = (ids: string[]) => ids.map(name).join(", ");
  return (
    <section id="humometro" className="card space-y-3" data-testid="humometro">
      <h2 className="font-semibold">Humómetro</h2>
      <p className="text-xs text-muted">Humor sin efecto en el mercado. Tu pronóstico se revela después del cierre de las votaciones.</p>

      {showForm && (
        <>
          <p className="text-sm text-muted">
            {c.last_scores.length ? `Tus últimas notas: ${c.last_scores.map(n1).join(" · ")}.` : "Aún no tienes notas esta temporada."}
            {c.season_avg != null && ` Media: ${n1(c.season_avg)}.`}
            {c.goals_pm != null && ` Goles por partido: ${fmt2(c.goals_pm)}.`}
            {c.assists_pm != null && ` Asistencias por partido: ${fmt2(c.assists_pm)}.`}
          </p>
          <HumometroForm action={saveExpectation.bind(null, matchId)} saved={e.mine} />
        </>
      )}

      {!showForm && e.mine && e.state !== "resolved" && (
        <p className="text-sm">
          {e.state === "void" ? "Pronóstico anulado: no jugaste. Sin penalización."
            : e.state === "pending" ? "Estamos esperando las votaciones."
            : "Pronóstico bloqueado."}
        </p>
      )}

      {list.length > 0 && (
        <div className="space-y-2">
          {list.map((i) => (
            <div key={i.player_id} className="rounded-[var(--me-radius-sm)] border border-line p-3 text-sm">
              <p className="font-semibold">{name(i.player_id)}</p>
              <p className="text-muted">
                Esperaba {n1(i.exp_rating)} · {i.exp_goals} g · {i.exp_assists} a
                {i.real_rating != null ? <> · Real {n1(i.real_rating)}{i.real_goals != null && ` · ${i.real_goals} g`}{i.real_assists != null && ` · ${i.real_assists} a`}</> : " · Sin nota suficiente"}
              </p>
              {i.exp_mvp != null && <p className="text-muted">¿MVP? Dijo que {i.exp_mvp ? "sí" : "no"} · {i.real_mvp ? "Fue MVP" : "No fue MVP"}</p>}
              {i.d_rating != null && <p>Diferencia {fmt2(i.d_rating, true)} · {label(i.label)}</p>}
            </div>
          ))}
          {x!.worst.length > 0 && <p className="text-sm">Mayor brecha: <strong>{who(x!.worst)}</strong></p>}
          {x!.best.length > 0 && <p className="text-sm">Mayor sorpresa: <strong>{who(x!.best)}</strong></p>}
        </div>
      )}
    </section>
  );
}
