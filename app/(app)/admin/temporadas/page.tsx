import Link from "next/link";
import { notFound } from "next/navigation";
import { requireMember } from "@/lib/session";
import { fmtDate } from "@/lib/matches";
import type { Season } from "@/lib/seasons";
import { ActionForm } from "../../../ui";
import { Section } from "../admin-ui";
import { saveSeason } from "../actions";

export default async function TemporadasPage() {
  const { supabase, player } = await requireMember();
  if (!player.is_admin) notFound();
  const { data, error } = await supabase.rpc("season_list");
  if (error) throw new Error(`season_list: ${error.message}`);
  const seasons = (data ?? []) as Season[];

  return (
    <>
      <nav className="text-sm text-muted">
        <Link href="/admin" className="min-h-11 content-center">← Admin</Link>
      </nav>
      <h1>Temporadas</h1>

      <Section icon="trophy" title="Temporadas" desc="Un partido es de la temporada con el inicio más reciente anterior a su fecha">
        <ul className="flex flex-col">
          {seasons.map((s) => (
            <li key={s.id} className="flex items-center gap-3 border-b border-line py-2 first:pt-0 last:border-0 last:pb-0">
              <div className="min-w-0 flex-1">
                <p className="font-medium">{s.label}</p>
                <p className="text-xs text-muted">
                  {fmtDate(s.starts_on)} → {fmtDate(s.ends_on)} (fin previsto) · {s.matches} {s.matches === 1 ? "partido" : "partidos"}
                </p>
              </div>
              {s.is_current && <span className="chip shrink-0 whitespace-nowrap text-xs text-accent">Actual</span>}
            </li>
          ))}
        </ul>
      </Section>

      <Section icon="vote" title="Crear o editar" desc="Las fechas no pueden solaparse">
        <ActionForm action={saveSeason} className="flex flex-col gap-4">
          <div className="grid grid-cols-[repeat(2,minmax(0,1fr))] gap-3">
            <div className="min-w-0">
              <label className="label" htmlFor="season-id">Temporada</label>
              <select id="season-id" name="id" className="input">
                <option value="">Nueva</option>
                {seasons.map((s) => <option key={s.id} value={s.id}>{s.label}</option>)}
              </select>
            </div>
            <div className="min-w-0">
              <label className="label" htmlFor="season-label">Etiqueta</label>
              <input id="season-label" name="label" required pattern="\d{4}/\d{2}" placeholder="2027/28" className="input" />
            </div>
            <div className="min-w-0">
              <label className="label" htmlFor="season-start">Inicio</label>
              <input id="season-start" name="starts_on" type="date" required className="input w-full min-w-0" />
            </div>
            <div className="min-w-0">
              <label className="label" htmlFor="season-end">Fin previsto</label>
              <input id="season-end" name="ends_on" type="date" required className="input w-full min-w-0" />
            </div>
          </div>
          <p className="-mt-1 text-xs text-danger">
            Cambiar el inicio mueve partidos entre temporadas y puede abrir o cerrar la temporada actual (trofeos de fin de temporada y plazo de informes).
          </p>
          <button className="btn w-full">Guardar temporada</button>
        </ActionForm>
      </Section>
    </>
  );
}
