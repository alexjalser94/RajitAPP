// ADN futbolístico (0161/0163): tipos y textos. Solo agregados publicados; nunca votos ni autores.
export type AdnArchetype = { id: string; ord: number; name: string; emoji: string; family: string; phrase: string };
export type AdnState = "evaluacion" | "sin_dominante" | "consolidado" | "desactualizado";
export type AdnEvidence = { m: string; v: number; d: number | null; a: string };
export type AdnCut = {
  season_id: number;
  upto: number;
  published_at: string;
  state: AdnState;
  primary_id: string | null;
  primary_score: number | null;
  secondary_id: string | null;
  secondary_score: number | null;
  evidence?: AdnEvidence[];
};
export type PlayerAdn = { current: (AdnCut & { archived: boolean }) | null; reference: AdnCut | null; history: AdnCut[] };
export type TeamAdn = {
  season_id: number;
  upto: number;
  published_at: string;
  classified: number;
  evaluating: number;
  no_dominant: number;
  stale: number;
  archetypes: Record<string, number>;
  families: Record<string, number>;
};

export const ADN_FAMILIES: Record<string, string> = {
  rendimiento: "Rendimiento deportivo",
  chapas: "Chapas",
  comportamiento: "Comportamiento deportivo",
  compromiso: "Compromiso",
  personalidad: "Personalidad en RajitAPP",
};

const num = (v: number) => Number(v).toLocaleString("es-ES", { maximumFractionDigits: 2 });

/** Una prueba publicada, con su denominador. `badges` traduce las claves de chapa. */
export function adnEvidence(e: Pick<AdnEvidence, "m" | "v" | "d">, badges: Record<string, string> = {}): [string, string] {
  const v = num(e.v);
  const of = e.d == null ? v : `${v} de ${e.d}`;
  const over = (unit: string) => (e.d == null ? v : `${v} en ${e.d} ${unit}`);
  if (e.m.startsWith("chapa:")) return [`Partidos recibiendo ${badges[e.m.slice(6)] ?? e.m.slice(6)}`, of];
  switch (e.m) {
    case "nota": return ["Nota oficial media", over("partidos")];
    case "mvp": return ["Premios MVP", over("partidos")];
    case "nvp": return ["Premios Vaya día", over("partidos")];
    case "positivas": return ["Partidos con chapas positivas", of];
    case "goles": return ["Goles", over("partidos")];
    case "asistencias": return ["Asistencias", over("partidos")];
    case "tarjetas": return ["Tarjetas", over("partidos")];
    case "dispersion": return ["Variación de las notas", over("partidos")];
    case "tendencia": return ["Tendencia de la nota", over("partidos")];
    case "presencia": return ["Partidos jugados", of];
    case "suplencias": return ["Suplencias", of];
    case "retos": return ["Retos ganados", of];
    case "misiones": return ["Misiones cumplidas", of];
    case "portadas": return ["Portadas en El Rajitas", of];
    case "humo_error": return ["Error medio de sus pronósticos", over("pronósticos")];
    case "humo_sesgo": return ["Cuánto se pasa en sus pronósticos", over("pronósticos")];
    case "valor": return ["Valor de mercado", `${v} €`];
    case "valor_deportivo": return ["Variación deportiva del valor", `${v} €`];
    case "trofeos": return ["Trofeos", v];
    default: return [e.m, of];
  }
}
