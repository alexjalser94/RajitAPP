import { MONTH_AWARDS, fmtAwardValue, type MonthAwards, type MonthBadge, type MonthHolder, type MonthMoney } from "@/lib/monthly";
import { fmtEur } from "@/lib/market";
import { signAvatars } from "@/lib/session";
import type { createClient } from "@/lib/supabase/server";
import { Avatar } from "../../../ui";

type Client = Awaited<ReturnType<typeof createClient>>;

const FAMILIES = [["pos", "Positivos"], ["neg", "Negativos"], ["extra", "Complementarios"]] as const;

// RajitAwards del mes (0099): premios automáticos derivados.
export async function MonthlyAwards({ supabase, month }: { supabase: Client; month: string }) {
  const [{ data }, { data: money, error }] = await Promise.all([
    supabase.rpc("month_awards", { p_month: month }),
    supabase.rpc("month_money", { p_month: month }),
  ]);
  if (error) console.error("month_money", error.message);
  const d = data as MonthAwards | null;
  const cash = money as MonthMoney | null;
  if (!d) return null;
  const urls = await signAvatars(supabase, [
    ...d.awards.flatMap((a) => a.holders.map((h) => h.avatar_path)),
    ...[d.badges.positive, d.badges.negative].flatMap((b) => b?.holders.map((h) => h.avatar_path) ?? []),
  ]);
  const byKey = new Map(d.awards.map((a) => [a.key, a]));
  const [main, rest] = [MONTH_AWARDS.slice(0, 2), MONTH_AWARDS.slice(2)];
  const chip =
    d.status === "final" ? "Definitivo" : d.status === "empty" ? "Sin partidos" : `Provisional · ${d.pending} por cerrar`;

  const holders = (hs: MonthHolder[]) => (
    <span className="flex min-w-0 flex-wrap items-center gap-1">
      {hs.map((h) => (
        <span key={h.player_id} className="flex min-w-0 items-center gap-1">
          <Avatar url={urls[h.avatar_path ?? ""]} name={h.display_name} size={24} />
          <span className="truncate text-sm">{h.display_name}</span>
        </span>
      ))}
    </span>
  );
  const empty = (key: string) => {
    const st = d.status_by_key[key];
    return (
      <span className="text-xs text-muted">
        {st?.status === "inactivo" ? "Inactivo" : "Desierto"}
        {st && <span className="block opacity-80">{st.reason}</span>}
      </span>
    );
  };
  const badge = (title: string, b: MonthBadge) =>
    b && (
      <div className="flex flex-col gap-1">
        <p className="text-xs text-muted">{title}: {b.emoji} {b.label} ({b.total})</p>
        {holders(b.holders)}
      </div>
    );

  return (
    <section className="card flex flex-col gap-4">
      <div className="flex items-center justify-between gap-2">
        <h2 className="text-lg font-bold">RajitAwards del mes</h2>
        <span className={`chip shrink-0 whitespace-nowrap text-xs ${d.status === "final" ? "text-accent" : "text-muted"}`}>{chip}</span>
      </div>

      {main.map((def) => {
        const a = byKey.get(def.key);
        return (
          <div key={def.key} className="flex flex-col gap-1">
            <p className="font-semibold">{def.emoji} {def.label}</p>
            {a ? (
              <div className="flex items-center justify-between gap-2">
                {holders(a.holders)}
                <span className="shrink-0 font-mono font-bold text-accent">{fmtAwardValue(a.value, def.unit)}</span>
              </div>
            ) : (
              empty(def.key)
            )}
          </div>
        );
      })}
      <p className="-mt-2 text-xs text-muted">Puntuación global de 0 a 100, no es la nota. Mínimo {d.min_matches} partidos.</p>
      {cash && Number(cash.pay) > 0 && (
        <p className="text-sm">
          {cash.frozen
            ? cash.holders.length
              ? `En el mercado: ${cash.holders.map((h) => `${h.display_name} ${Number(h.delta) > 0 ? "+" : "−"}${fmtEur(Math.abs(Number(h.delta)))}`).join(" · ")}`
              : "Sin premios en dinero este mes."
            : `Al cerrar el mes: Jugador del Mes +${fmtEur(Number(cash.pay))} y Paquete del Mes −${fmtEur(Number(cash.pay))} en el mercado.`}
        </p>
      )}

      {FAMILIES.map(([fam, title]) => (
        <div key={fam} className="flex flex-col gap-2">
          <h3 className="font-semibold">{title}</h3>
          <ul className="grid grid-cols-[repeat(auto-fill,minmax(9.5rem,1fr))] gap-2">
            {rest.filter((def) => def.fam === fam).map((def) => {
              const a = byKey.get(def.key);
              return (
                <li key={def.key} className={`flex flex-col gap-1 rounded-xl border p-2 ${def.neg ? "border-danger/40" : "border-line"} bg-sunken`}>
                  <p className="text-xs font-semibold">{def.emoji} {def.label}</p>
                  {a ? (
                    <>
                      {holders(a.holders)}
                      <span className="font-mono text-xs text-muted">{fmtAwardValue(a.value, def.unit)}</span>
                    </>
                  ) : (
                    empty(def.key)
                  )}
                </li>
              );
            })}
          </ul>
        </div>
      ))}

      {(d.badges.positive || d.badges.negative) && (
        <div className="flex flex-col gap-2">
          <h3 className="font-semibold">Chapa protagonista</h3>
          {badge("Positiva", d.badges.positive)}
          {badge("Negativa", d.badges.negative)}
        </div>
      )}

      {!!d.race.length && (
        <details>
          <summary className="cursor-pointer font-semibold">Carrera</summary>
          <table className="mt-2 w-full text-xs">
            <thead className="text-muted">
              <tr><th className="text-left">Jugador</th><th>PJ</th><th>S</th><th>N</th><th>P</th><th>C</th><th></th></tr>
            </thead>
            <tbody>
              {d.race.map((r) => (
                <tr key={r.player_id} className="text-center">
                  <td className="truncate text-left">{r.display_name}</td>
                  <td>{r.matches}</td>
                  {[r.s, r.n, r.p, r.c].map((v, i) => <td key={i} className="font-mono">{Number(v).toFixed(1).replace(".", ",")}</td>)}
                  <td>{r.eligible ? "✓" : r.can_reach ? "puede llegar" : "✗"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </details>
      )}
    </section>
  );
}
