import Link from "next/link";
import { getStandings } from "@/lib/league";

// Posición del equipo en la liga, junto al logo (barra superior de inicio).
export async function StandingsChip() {
  const us = (await getStandings())?.find((r) => r.isUs);
  if (!us) return null;
  return (
    <Link href="/liga" aria-label={`Clasificación de la liga: ${us.pos}º con ${us.pts} puntos`} className="inline-flex items-center gap-1.5 rounded-full border border-line bg-raised px-3 py-1.5 text-sm font-bold">
      <span className="text-accent">{us.pos}º</span>
      <span>{us.pts} pts</span>
    </Link>
  );
}
