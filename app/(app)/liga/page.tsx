import { requireMember } from "@/lib/session";
import { getStandings } from "@/lib/league";
import { Standings } from "./standings";

export default async function LigaPage() {
  await requireMember();
  const rows = await getStandings();
  return (
    <>
      <h1>Clasificación de la liga</h1>
      {rows && <p className="text-sm text-muted">Fútbol 7 Senior Primera División · Temporada 26/27 · {rows.length} equipos</p>}
      <Standings rows={rows} />
    </>
  );
}
