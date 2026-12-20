import { after } from "next/server";
import { syncCalendar } from "@/lib/sync-calendar";

let lastLazy = 0; // por instancia: evita machacar la web de la liga si se abre la app muchas veces

type M = { played_on: string; kickoff: string | null; finished: boolean };

const tz = { timeZone: "Europe/Madrid" } as const;

// Refresco del marcador en segundo plano: el dia del partido, 1 h despues de su inicio; y al dia siguiente
// (lunes por la manana incluido) desde las 07:00 si sigue sin terminar. Los crons de Hobby no son puntuales.
export function lazyResultSync(matches: M[]) {
  if (Date.now() - lastLazy < 300_000) return;
  const now = new Date();
  const today = now.toLocaleDateString("en-CA", tz);
  const yesterday = new Date(now.getTime() - 86_400_000).toLocaleDateString("en-CA", tz);
  const [h, mi] = now.toLocaleTimeString("en-GB", { ...tz, hour12: false }).split(":").map(Number);
  const min = h * 60 + mi;
  const due = matches.some((m) => {
    if (m.finished || !m.kickoff) return false;
    if (m.played_on === yesterday) return min >= 7 * 60;
    if (m.played_on !== today) return false;
    const [kh, km] = m.kickoff.split(":").map(Number);
    return min >= kh * 60 + km + 60;
  });
  if (!due) return;
  lastLazy = Date.now();
  after(async () => {
    const r = await syncCalendar({ today: true });
    if (!r.ok) console.error(`[lazy-sync] ${r.error}`);
  });
}
