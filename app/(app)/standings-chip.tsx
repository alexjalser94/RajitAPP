import Link from "next/link";
import { getStandings } from "@/lib/league";
import { TeamCrest } from "../ui";

// Clasificación del equipo (escudo, posición y puntos), junto al logo en la barra superior de inicio.
export async function StandingsChip() {
  const us = (await getStandings())?.find((r) => r.isUs);
  if (!us) return null;
  return (
    <Link
      href="/liga"
      aria-label={`Clasificación de la liga: ${us.pos}º con ${us.pts} puntos`}
      className="inline-flex items-center gap-2 rounded-2xl border border-line bg-raised py-1 pl-2 pr-3"
    >
      <TeamCrest name={us.name} size={28} />
      <span className="flex flex-col leading-tight">
        <span className="text-[10px] font-semibold uppercase tracking-wide text-muted">Clasificación</span>
        <span className="text-sm font-bold">
          <span className="text-accent">{us.pos}º</span> · {us.pts} pts
        </span>
      </span>
    </Link>
  );
}
