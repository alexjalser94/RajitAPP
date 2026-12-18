import Link from "next/link";
import { getStandings } from "@/lib/league";
import { TeamCrest } from "../ui";

// Clasificación del equipo (escudo, posición y puntos): caja compacta de 40 px junto al ticker de Inicio.
const box = "card flex min-h-10 max-w-[45%] shrink-0 items-center gap-2 !px-3 !py-1";
export async function StandingsChip() {
  const us = (await getStandings())?.find((r) => r.isUs);
  if (!us) return null;
  return (
    <Link
      href="/liga"
      aria-label={`Clasificación de la liga: ${us.pos}º con ${us.pts} puntos`}
      className={`${box} focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--color-brand)]`}
    >
      <TeamCrest name={us.name} size={24} />
      <span className="min-w-0 truncate text-sm font-bold">
        <span className="text-accent">{us.pos}º</span> · {us.pts} pts
      </span>
    </Link>
  );
}

export function StandingsChipSkeleton() {
  return <div className={`${box} shimmer w-28`} aria-hidden />;
}
