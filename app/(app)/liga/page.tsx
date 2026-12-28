import { Suspense } from "react";
import { requireMember } from "@/lib/session";
import { getStandings } from "@/lib/league";
import { Standings } from "./standings";
import Loading from "../loading";

// El título es estático (se precarga con el enlace); la tabla llega después.
export default function LigaPage() {
  return (
    <>
      <h1>Clasificación de la liga</h1>
      <Suspense fallback={<Loading />}>
        <Clasificacion />
      </Suspense>
    </>
  );
}

async function Clasificacion() {
  await requireMember();
  const rows = await getStandings();
  return (
    <>
      {rows && <p className="text-sm text-muted">Fútbol 7 Senior Primera División · Temporada 26/27 · {rows.length} equipos</p>}
      <Standings rows={rows} />
    </>
  );
}
